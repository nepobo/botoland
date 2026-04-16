# Background job to poll Telegram updates for channels in polling mode
# This is used in development environment as an alternative to webhooks
class TelegramPollingJob < ApplicationJob
  queue_as :default

  # Process updates for all active Telegram channels in polling mode
  def perform
    puts "[TelegramPollingJob] Starting poll at #{Time.current}"
    active_channels = ChatbotChannel.telegram_polling
    puts "[TelegramPollingJob] Found #{active_channels.count} active Telegram polling channels"
    
    active_channels.find_each do |channel|
      poll_updates_for_channel(channel)
    end
    
    puts "[TelegramPollingJob] Polling cycle completed at #{Time.current}"
  end

  private

  def poll_updates_for_channel(channel)
    inbound_name = channel.inbound_channel_name.present? ? channel.inbound_channel_name : "not configured"
    outbound_name = channel.outbound_channel_name.present? ? channel.outbound_channel_name : "not configured"
    
    puts "[TelegramPollingJob] Polling channel #{channel.id} (#{channel.name})"
    puts "[TelegramPollingJob]   Inbound from: #{inbound_name}"
    puts "[TelegramPollingJob]   Outbound to: #{outbound_name}"
    puts "[TelegramPollingJob]   Note: Handles private chats, groups AND channel posts (if bot is admin)"
    
    return unless channel.ai_agent.published?
    if !channel.ai_agent.published?
      puts "[TelegramPollingJob]   ✗ AiAgent not published, skipping"
      return
    end

    require "net/http"
    require "json"

    # Test bot accessibility first
    puts "[TelegramPollingJob]   Testing bot accessibility..."
    bot_test = test_bot_access(channel)
    unless bot_test[:success]
      puts "[TelegramPollingJob]   ✗ Bot access failed: #{bot_test[:error]}"
      return
    end
    puts "[TelegramPollingJob]   ✓ Bot accessible: @#{bot_test[:username]}"

    # Get last processed update_id from settings
    offset = channel.settings["last_update_id"].to_i + 1
    puts "[TelegramPollingJob]   Polling from offset: #{offset}"

    # Call getUpdates API
    uri = URI("https://api.telegram.org/bot#{channel.settings['bot_token']}/getUpdates")
    uri.query = URI.encode_www_form(
      offset: offset,
      limit: 100,
      timeout: 10
    )

    puts "[TelegramPollingJob]   Requesting updates from Telegram API..."
    response = Net::HTTP.get_response(uri)
    result = JSON.parse(response.body)
    
    unless result["ok"]
      puts "[TelegramPollingJob]   ✗ API Error: #{result['description']}"
      return
    end
    
    puts "[TelegramPollingJob]   ✓ API response: ok=true, updates count=#{result['result']&.count || 0}"

    if result["result"].any?
      updates = result["result"]
      puts "[TelegramPollingJob]   ✓ Received #{updates.count} update(s)"

      updates.each_with_index do |update, idx|
        puts "[TelegramPollingJob]   Processing update #{idx + 1}/#{updates.count}..."
        process_update(channel, update)
      end

      # Store last processed update_id
      last_update_id = updates.last["update_id"]
      channel.settings["last_update_id"] = last_update_id
      channel.last_poll_at = Time.current
      channel.save!
      puts "[TelegramPollingJob]   ✓ Stored last_update_id: #{last_update_id}"
    else
      # Just update poll timestamp
      channel.update_column(:last_poll_at, Time.current)
      puts "[TelegramPollingJob]   No new updates available"
      puts "[TelegramPollingJob]   → For channel posts: make sure @nepobo_bot is added as ADMIN to #{inbound_name}"
    end
  rescue StandardError => e
    puts "[TelegramPollingJob]   ✗ ERROR: #{e.class} - #{e.message}"
    if e.message.include?("Conflict")
      puts "[TelegramPollingJob]      This usually means another polling request is already running"
    end
    puts e.backtrace.first(3).map { |line| "     #{line}" }
    Rails.logger.error "Telegram polling error for channel #{channel.id}: #{e.message}"
    channel.update(
      last_outbound_error: e.message,
      last_poll_at: Time.current
    )
  end

  def test_bot_access(channel)
    require "net/http"
    require "json"

    uri = URI("https://api.telegram.org/bot#{channel.settings['bot_token']}/getMe")
    response = Net::HTTP.get_response(uri)
    result = JSON.parse(response.body)

    if result["ok"]
      { success: true, username: result.dig("result", "username"), first_name: result.dig("result", "first_name") }
    else
      { success: false, error: result["description"] || "Unknown error" }
    end
  rescue StandardError => e
    { success: false, error: e.message }
  end

  def process_update(channel, update)
    # Support both regular messages (from users/groups) and channel posts
    message_data = update["message"] || update["edited_message"] ||
                   update["channel_post"] || update["edited_channel_post"]
    update_type = if update["channel_post"] || update["edited_channel_post"]
      "channel_post"
    else
      "message"
    end

    return unless message_data

    # Channel posts don't have "from" field, but have "sender_chat"
    external_user_id = if update_type == "channel_post"
      message_data.dig("sender_chat", "id").to_s
    else
      message_data.dig("from", "id").to_s
    end
    sender_name = message_data.dig("from", "first_name") ||
                  message_data.dig("sender_chat", "title") ||
                  "Unknown"
    message_text = message_data["text"]
    chat_id = message_data.dig("chat", "id").to_s
    chat_type = message_data.dig("chat", "type")

    puts "[TelegramPollingJob]   Type: #{update_type} from #{chat_type}"
    puts "[TelegramPollingJob]   Sender: #{sender_name} (#{external_user_id})"
    puts "[TelegramPollingJob]   Text: #{message_text&.truncate(80)}"

    return if message_text.blank?

    # Find or create conversation
    conversation = channel.ai_agent.conversations.find_or_create_by!(
      chatbot_channel: channel,
      external_user_id: external_user_id
    ) do |conv|
      conv.started_at = Time.current
      conv.last_message_at = Time.current
    end

    puts "[TelegramPollingJob]   ✓ Conversation #{conversation.id} created/found"

    ChannelMessageAuditLogger.log(
      channel: channel,
      action: "channel_message.telegram.polling_incoming_message",
      conversation: conversation,
      metadata: {
        update_id: update["update_id"],
        update_type: update_type,
        message_text: message_text,
        sender_name: sender_name,
        chat_type: chat_type,
        chat_id: chat_id,
        inbound_channel: channel.inbound_channel_name
      }
    )

    # Process message synchronously (polling runs in short-lived rails runner process,
    # async adapter jobs would be lost when the process exits)
    ProcessTelegramMessageJob.perform_now(
      conversation_id: conversation.id,
      message_text: message_text,
      update_id: update["update_id"]
    )

    ChannelMessageAuditLogger.log(
      channel: channel,
      action: "channel_message.telegram.polling_enqueued",
      conversation: conversation,
      metadata: {
        update_id: update["update_id"],
        message_text: message_text,
        inbound_channel: channel.inbound_channel_name
      }
    )

    puts "[TelegramPollingJob]   ✓ Message processed"
  end
end
