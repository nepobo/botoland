# Handle incoming Max messenger webhook events
# Max API sends updates with update_type field and message body structure:
# { "update_type": "message_created", "message": { "sender": { "user_id": 123 },
#   "body": { "mid": "mid.xxx", "text": "Hello" } } }
# Authorization is verified via X-Max-Bot-Api-Secret header (registered secret = api_key setting)
module Webhooks
  class MaxController < ApplicationController
    skip_before_action :verify_authenticity_token
    before_action :set_channel
    before_action :verify_webhook_secret
    before_action :verify_published_status

    # POST /webhooks/max/:id
    def create
      update_type = params[:update_type]

      case update_type
      when "message_created"
        process_message
      else
        head :ok
      end
    end

    private

    def set_channel
      @channel = ChatbotChannel.find(params[:id])
      @ai_agent = @channel.ai_agent
    end

    # Verify the X-Max-Bot-Api-Secret header matches the stored api_key.
    # When registering the webhook via POST /subscriptions, we pass api_key as the secret.
    def verify_webhook_secret
      expected_secret = @channel.settings["api_key"]
      provided_secret = request.headers["X-Max-Bot-Api-Secret"]

      # Allow requests without the header only when no api_key is configured (dev/test)
      return if expected_secret.blank?
      return if expected_secret == provided_secret

      Rails.logger.warn "Max messenger webhook secret mismatch for channel #{@channel.id}"
      head :forbidden
      nil
    end

    def verify_published_status
      return if @channel.can_receive_messages?

      Rails.logger.warn "Received webhook for unavailable channel: #{@channel.id}"
      head :forbidden
      nil
    end

    def process_message
      message_data = params[:message]
      return head :ok if message_data.blank?

      # Extract fields from the real Max API message structure
      message_mid = message_data.dig(:body, :mid)
      external_user_id = message_data.dig(:sender, :user_id).to_s
      message_text = message_data.dig(:body, :text)

      ChannelMessageAuditLogger.log(
        channel: @channel,
        action: "channel_message.max.webhook_received",
        metadata: { max_message_mid: message_mid, external_user_id: external_user_id }
      )

      # Deduplicate by message mid
      if processed_message?(message_mid)
        ChannelMessageAuditLogger.log(
          channel: @channel,
          action: "channel_message.max.duplicate_ignored",
          metadata: { max_message_mid: message_mid }
        )
        return head :ok
      end

      return head :ok if message_text.blank?
      return head :ok if external_user_id.blank?

      # Find or create conversation
      conversation = find_or_create_conversation(external_user_id)

      ChannelMessageAuditLogger.log(
        channel: @channel,
        action: "channel_message.max.incoming_message",
        conversation: conversation,
        metadata: {
          max_message_mid: message_mid,
          message_text: message_text
        }
      )

      # Process message in background
      ProcessMaxMessageJob.perform_later(
        conversation_id: conversation.id,
        message_text: message_text,
        max_message_id: message_mid
      )

      ChannelMessageAuditLogger.log(
        channel: @channel,
        action: "channel_message.max.enqueued",
        conversation: conversation,
        metadata: { max_message_mid: message_mid }
      )

      render json: { ok: true }
    rescue StandardError => e
      Rails.logger.error "Max messenger webhook error: #{e.message}"
      Rails.logger.error e.backtrace.join("\n")
      @channel.update(last_outbound_error: e.message)

      ChannelMessageAuditLogger.log(
        channel: @channel,
        action: "channel_message.max.webhook_error",
        metadata: { error: e.message }
      )

      head :internal_server_error
    end

    def processed_message?(message_id)
      return false if message_id.blank?

      cache_key = "max:message:#{@channel.id}:#{message_id}"

      if Rails.cache.exist?(cache_key)
        true
      else
        Rails.cache.write(cache_key, true, expires_in: 24.hours)
        false
      end
    end

    def find_or_create_conversation(external_user_id)
      conversation = @ai_agent.conversations.find_or_create_by!(
        chatbot_channel: @channel,
        external_user_id: external_user_id
      ) do |conv|
        conv.started_at = Time.current
      end

      conversation.update_column(:last_message_at, Time.current)
      conversation
    end
  end
end
