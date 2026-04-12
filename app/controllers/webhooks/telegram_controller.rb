# Handle incoming Telegram webhook events
module Webhooks
  class TelegramController < ApplicationController
    skip_before_action :verify_authenticity_token
    before_action :set_channel
    before_action :verify_published_status

    # POST /webhooks/telegram/:id
    def create
      update = params[:message] || params[:edited_message]
      
      return head :ok if update.blank?

      # Deduplicate by update_id
      return head :ok if processed_update?(params[:update_id])

      # Extract user and message
      external_user_id = update.dig(:from, :id).to_s
      message_text = update[:text]

      return head :ok if message_text.blank?

      # Find or create conversation
      conversation = find_or_create_conversation(external_user_id)

      # Process message in background
      ProcessTelegramMessageJob.perform_later(
        conversation_id: conversation.id,
        message_text: message_text,
        update_id: params[:update_id]
      )

      head :ok
    rescue StandardError => e
      Rails.logger.error "Telegram webhook error: #{e.message}"
      Rails.logger.error e.backtrace.join("\n")
      
      @channel.update(
        status: :error,
        last_outbound_error: e.message
      )
      
      head :internal_server_error
    end

    private

    def set_channel
      @channel = ChatbotChannel.find(params[:id])
      @chatbot = @channel.chatbot
    end

    def verify_published_status
      unless @chatbot.published?
        Rails.logger.warn "Received webhook for unpublished bot: #{@chatbot.id}"
        head :forbidden
        return
      end

      if @channel.blocked?
        Rails.logger.warn "Received webhook for blocked channel: #{@channel.id}"
        head :forbidden
        return
      end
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
      @chatbot.conversations.find_or_create_by!(
        chatbot_channel: @channel,
        external_user_id: external_user_id
      ) do |conv|
        conv.started_at = Time.current
        conv.last_message_at = Time.current
      end
    end
  end
end
