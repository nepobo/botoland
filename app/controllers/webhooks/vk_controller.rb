# Handle incoming VK webhook events
module Webhooks
  class VkController < ApplicationController
    skip_before_action :verify_authenticity_token
    before_action :set_channel
    before_action :verify_secret_key
    before_action :verify_published_status, except: [:confirmation]

    # POST /webhooks/vk/:id
    def create
      case params[:type]
      when "confirmation"
        confirmation
      when "message_new"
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

    def verify_secret_key
      secret = @channel.settings["secret_key"]
      provided_secret = params[:secret]

      return if secret == provided_secret

      Rails.logger.warn "VK webhook secret mismatch for channel #{@channel.id}"
      head :forbidden
      nil
    end

    def verify_published_status
      return if @channel.can_receive_messages?

      Rails.logger.warn "Received webhook for unavailable channel: #{@channel.id}"
      head :forbidden
      nil
    end

    def confirmation
      confirmation_code = @channel.settings["confirmation_code"]
      render plain: confirmation_code
    end

    def process_message
      message_data = params.dig(:object, :message)
      return head :ok if message_data.blank?

      ChannelMessageAuditLogger.log(
        channel: @channel,
        action: "channel_message.vk.webhook_received",
        metadata: { vk_message_id: message_data[:id] }
      )

      # Deduplicate by message id
      if processed_message?(message_data[:id])
        ChannelMessageAuditLogger.log(
          channel: @channel,
          action: "channel_message.vk.duplicate_ignored",
          metadata: { vk_message_id: message_data[:id] }
        )
        return head :ok
      end

      external_user_id = message_data[:from_id].to_s
      message_text = message_data[:text]

      return head :ok if message_text.blank?

      # Find or create conversation
      conversation = find_or_create_conversation(external_user_id)

      ChannelMessageAuditLogger.log(
        channel: @channel,
        action: "channel_message.vk.incoming_message",
        conversation: conversation,
        metadata: {
          vk_message_id: message_data[:id],
          message_text: message_text
        }
      )

      # Process message in background
      ProcessVkMessageJob.perform_later(
        conversation_id: conversation.id,
        message_text: message_text,
        vk_message_id: message_data[:id]
      )

      ChannelMessageAuditLogger.log(
        channel: @channel,
        action: "channel_message.vk.enqueued",
        conversation: conversation,
        metadata: { vk_message_id: message_data[:id] }
      )

      render json: { ok: true }
    rescue StandardError => e
      Rails.logger.error "VK webhook error: #{e.message}"
      Rails.logger.error e.backtrace.join("\n")
      @channel.update(last_outbound_error: e.message)

      ChannelMessageAuditLogger.log(
        channel: @channel,
        action: "channel_message.vk.webhook_error",
        metadata: { error: e.message }
      )

      head :internal_server_error
    end

    def processed_message?(message_id)
      cache_key = "vk:message:#{@channel.id}:#{message_id}"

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
