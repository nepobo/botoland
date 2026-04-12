# Background job to poll Telegram updates for channels in polling mode
# This is used in development environment as an alternative to webhooks
class TelegramPollingJob < ApplicationJob
  queue_as :default

  # Process updates for all active Telegram channels in polling mode
  def perform
    ChatbotChannel.telegram_polling.find_each do |channel|
      poll_updates_for_channel(channel)
    end
  end

  private

  def poll_updates_for_channel(channel)
    return unless channel.chatbot.published?

    require 'net/http'
    require 'json'

    # Get last processed update_id from settings
    offset = (channel.settings['last_update_id'].to_i || 0) + 1

    # Call getUpdates API
    uri = URI("https://api.telegram.org/bot#{channel.settings['bot_token']}/getUpdates")
    uri.query = URI.encode_www_form(
      offset: offset,
      limit: 100,
      timeout: 10
    )

    response = Net::HTTP.get_response(uri)
    result = JSON.parse(response.body)

    if result['ok'] && result['result'].any?
      updates = result['result']
      
      updates.each do |update|
        process_update(channel, update)
      end

      # Store last processed update_id
      last_update_id = updates.last['update_id']
      channel.settings['last_update_id'] = last_update_id
      channel.last_poll_at = Time.current
      channel.save!
    else
      # Just update poll timestamp
      channel.update_column(:last_poll_at, Time.current)
    end

  rescue StandardError => e
    Rails.logger.error "Telegram polling error for channel #{channel.id}: #{e.message}"
    channel.update(
      last_outbound_error: e.message,
      last_poll_at: Time.current
    )
  end

  def process_update(channel, update)
    message_data = update['message'] || update['edited_message']
    return unless message_data

    external_user_id = message_data.dig('from', 'id').to_s
    message_text = message_data['text']
    return if message_text.blank?

    # Find or create conversation
    conversation = channel.chatbot.conversations.find_or_create_by!(
      chatbot_channel: channel,
      external_user_id: external_user_id
    ) do |conv|
      conv.started_at = Time.current
      conv.last_message_at = Time.current
    end

    # Process message in background (reuse existing job)
    ProcessTelegramMessageJob.perform_later(
      conversation_id: conversation.id,
      message_text: message_text,
      update_id: update['update_id']
    )
  end
end
