# Background job to poll Max messenger updates for channels in polling mode.
# Uses the Max API long-polling endpoint GET /updates with a marker for pagination.
# Used in development as an alternative to webhooks (which require HTTPS).
class MaxPollingJob < ApplicationJob
  queue_as :default

  MAX_API_BASE = "https://platform-api.max.ru"

  def perform
    Rails.logger.debug { "[MaxPollingJob] Starting poll at #{Time.current}" }
    active_channels = ChatbotChannel.maxim_polling
    Rails.logger.debug { "[MaxPollingJob] Found #{active_channels.count} active Max polling channels" }

    active_channels.find_each do |channel|
      poll_updates_for_channel(channel)
    end

    Rails.logger.debug { "[MaxPollingJob] Polling cycle completed at #{Time.current}" }
  end

  private

  def poll_updates_for_channel(channel)
    return unless channel.ai_agent.published?

    api_key = channel.settings["api_key"]
    if api_key.blank?
      Rails.logger.warn "[MaxPollingJob] Channel #{channel.id} has no api_key, skipping"
      return
    end

    require "net/http"
    require "json"

    marker = channel.settings["last_marker"]

    uri = URI("#{MAX_API_BASE}/updates")
    query_params = { limit: 100, timeout: 10 }
    query_params[:marker] = marker if marker.present?
    uri.query = URI.encode_www_form(query_params)

    req = Net::HTTP::Get.new(uri)
    req["Authorization"] = api_key

    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = true
    http.read_timeout = 20

    Rails.logger.debug { "[MaxPollingJob] Polling channel #{channel.id} (#{channel.name}), marker=#{marker.inspect}" }

    response = http.request(req)
    result = JSON.parse(response.body)

    updates = result["updates"] || []
    new_marker = result["marker"]

    Rails.logger.debug { "[MaxPollingJob] Channel #{channel.id}: #{updates.count} update(s)" }

    updates.each do |update|
      process_update(channel, update) if update["update_type"] == "message_created"
    end

    # Always persist the new marker so next poll fetches only new updates
    if new_marker && new_marker != marker
      channel.settings["last_marker"] = new_marker
      channel.last_poll_at = Time.current
      channel.save!
    elsif updates.any?
      channel.update_column(:last_poll_at, Time.current)
    else
      channel.update_column(:last_poll_at, Time.current)
    end
  rescue StandardError => e
    Rails.logger.error "[MaxPollingJob] Error polling channel #{channel.id}: #{e.class} - #{e.message}"
    channel.update(last_outbound_error: e.message, last_poll_at: Time.current)
  end

  def process_update(channel, update)
    message_data = update["message"]
    return unless message_data

    external_user_id = message_data.dig("sender", "user_id").to_s
    message_text = message_data.dig("body", "text")
    message_mid = message_data.dig("body", "mid")

    return if message_text.blank?
    return if external_user_id.blank?

    # Deduplicate by message mid to avoid processing the same message twice
    if message_mid.present?
      cache_key = "max:message:#{channel.id}:#{message_mid}"
      return if Rails.cache.exist?(cache_key)

      Rails.cache.write(cache_key, true, expires_in: 24.hours)
    end

    conversation = channel.ai_agent.conversations.find_or_create_by!(
      chatbot_channel: channel,
      external_user_id: external_user_id
    ) do |conv|
      conv.started_at = Time.current
    end

    conversation.update_column(:last_message_at, Time.current)

    ChannelMessageAuditLogger.log(
      channel: channel,
      action: "channel_message.max.polling_incoming_message",
      conversation: conversation,
      metadata: {
        message_mid: message_mid,
        message_text: message_text,
        external_user_id: external_user_id
      }
    )

    # Process synchronously so the reply goes out before the next poll cycle
    ProcessMaxMessageJob.perform_now(
      conversation_id: conversation.id,
      message_text: message_text,
      max_message_id: message_mid
    )

    ChannelMessageAuditLogger.log(
      channel: channel,
      action: "channel_message.max.polling_processed",
      conversation: conversation,
      metadata: { message_mid: message_mid }
    )

    Rails.logger.debug { "[MaxPollingJob] Processed message #{message_mid} for conversation #{conversation.id}" }
  rescue StandardError => e
    Rails.logger.error "[MaxPollingJob] Error processing update for channel #{channel.id}: #{e.message}"
  end
end
