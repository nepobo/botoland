# Handle incoming Telegram webhook events
module Webhooks
  class TelegramController < ApplicationController
    skip_before_action :verify_authenticity_token
    before_action :set_channel
    before_action :verify_published_status

    # POST /webhooks/telegram/:id
    def create
      inbound_name = @channel.inbound_channel_name.present? ? @channel.inbound_channel_name : "not configured"
      
      # Support both regular messages and channel posts
      update = params[:message] || params[:edited_message] ||
               params[:channel_post] || params[:edited_channel_post]

      return head :ok if update.blank?

      update_type = (params[:channel_post] || params[:edited_channel_post]).present? ? "channel_post" : "message"
      chat_type = update.dig("chat", "type")
      sender_name = update.dig("from", "first_name") ||
                    update.dig("sender_chat", "title") ||
                    "Unknown"

      Rails.logger.info "[Telegram Webhook] ✓ #{update_type} from #{chat_type} by #{sender_name}"

      ChannelMessageAuditLogger.log(
        channel: @channel,
        action: "channel_message.telegram.webhook_received",
        metadata: { 
          update_id: params[:update_id],
          inbound_channel: inbound_name,
          chat_type: chat_type,
          sender_name: sender_name
        }
      )

      # Deduplicate by update_id
      if processed_update?(params[:update_id])
        Rails.logger.debug "[Telegram Webhook] Duplicate update_id: #{params[:update_id]}"
        ChannelMessageAuditLogger.log(
          channel: @channel,
          action: "channel_message.telegram.duplicate_ignored",
          metadata: { update_id: params[:update_id], inbound_channel: inbound_name }
        )
        return head :ok
      end

      # Extract user and message
      # Channel posts use sender_chat.id instead of from.id
      external_user_id = (update.dig(:from, :id) || update.dig(:sender_chat, :id)).to_s
      message_text = update[:text]

      return head :ok if message_text.blank?

      # Find or create conversation
      conversation = find_or_create_conversation(external_user_id)

      Rails.logger.info "[Telegram Webhook] Message from #{sender_name} (#{external_user_id}): #{message_text.truncate(50)}"
      
      ChannelMessageAuditLogger.log(
        channel: @channel,
        action: "channel_message.telegram.incoming_message",
        conversation: conversation,
        metadata: {
          update_id: params[:update_id],
          message_text: message_text,
          inbound_channel: inbound_name,
          chat_type: chat_type,
          sender_name: sender_name
        }
      )

      # Process message in background
      ProcessTelegramMessageJob.perform_later(
        conversation_id: conversation.id,
        message_text: message_text,
        update_id: params[:update_id]
      )

      ChannelMessageAuditLogger.log(
        channel: @channel,
        action: "channel_message.telegram.enqueued",
        conversation: conversation,
        metadata: { update_id: params[:update_id], inbound_channel: inbound_name }
      )

      head :ok
    rescue StandardError => e
      Rails.logger.error "Telegram webhook error: #{e.message}"
      Rails.logger.error e.backtrace.join("\n")

      @channel.update(last_outbound_error: e.message)

      ChannelMessageAuditLogger.log(
        channel: @channel,
        action: "channel_message.telegram.webhook_error",
        metadata: { error: e.message }
      )

      head :internal_server_error
    end

    private

    def set_channel
      @channel = ChatbotChannel.find(params[:id])
      @ai_agent = @channel.ai_agent
    end

    def verify_published_status
      return if @channel.can_receive_messages?

      Rails.logger.warn "Received webhook for unavailable channel: #{@channel.id}"
      head :forbidden
      nil
    end

    def processed_update?(update_id)
      # Check if this update_id was already processed (simple Redis-based deduplication)
      cache_key = "telegram:update:#{@channel.id}:#{update_id}"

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
