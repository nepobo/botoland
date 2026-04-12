# Handle incoming Max messenger webhook events
module Webhooks
  class MaxController < ApplicationController
    skip_before_action :verify_authenticity_token
    before_action :set_channel
    before_action :verify_api_key
    before_action :verify_published_status

    # POST /webhooks/max/:id
    def create
      event_type = params[:type]

      case event_type
      when 'message'
        process_message
      else
        head :ok
      end
    end

    private

    def set_channel
      @channel = ChatbotChannel.find(params[:id])
      @chatbot = @channel.chatbot
    end

    def verify_api_key
      api_key = @channel.settings['api_key']
      provided_key = request.headers['X-Max-API-Key']

      unless api_key == provided_key
        Rails.logger.warn "Max messenger API key mismatch for channel #{@channel.id}"
        head :forbidden
      end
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

    def process_message
      message_data = params[:message]
      return head :ok if message_data.blank?

      # Deduplicate by message id
      return head :ok if processed_message?(message_data[:id])

      external_user_id = message_data[:user_id].to_s
      message_text = message_data[:text]

      return head :ok if message_text.blank?

      # Find or create conversation
      conversation = find_or_create_conversation(external_user_id)

      # Process message in background
      ProcessMaxMessageJob.perform_later(
        conversation_id: conversation.id,
        message_text: message_text,
        max_message_id: message_data[:id]
      )

      render json: { ok: true }
    rescue StandardError => e
      Rails.logger.error "Max messenger webhook error: #{e.message}"
      Rails.logger.error e.backtrace.join("\n")
      
      @channel.update(
        status: :error,
        last_outbound_error: e.message
      )
      
      head :internal_server_error
    end

    def processed_message?(message_id)
      cache_key = "max:message:#{@channel.id}:#{message_id}"
      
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
