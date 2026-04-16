class ChatbotChannel < ApplicationRecord
  belongs_to :ai_agent
  has_many :conversations, dependent: :nullify

  enum :provider, { telegram: 0, vk: 1, maxim: 2 }
  enum :status, { draft: 0, active: 1, blocked: 2 }
  enum :connection_mode, { webhook: 0, polling: 1 }

  validates :provider, presence: true, uniqueness: { scope: :ai_agent_id }
  validates :name, length: { maximum: 100 }
  validates :outbound_channel_name, length: { maximum: 100 }
  validates :inbound_channel_name, length: { maximum: 100 }
  validate :validate_provider_settings
  validate :validate_connection_mode_for_provider

  scope :available, -> { where(status: %i[draft active]) }
  scope :operational, -> { where(status: :active) }
  scope :telegram_polling, -> { where(provider: :telegram, connection_mode: :polling, status: :active) }
  scope :maxim_polling, -> { where(provider: :maxim, connection_mode: :polling, status: :active) }

  # Activate (or unblock) the channel
  def activate!
    update(status: :active)
  end

  # Block the channel (disable it)
  def block!
    update(status: :blocked)
  end

  # Check if channel can receive messages
  def can_receive_messages?
    active? && ai_agent.published?
  end

  # Check if polling is available for this provider
  def polling_available?
    telegram? || maxim?
  end

  # Test connection to the messaging platform
  # @return [Hash] { success: Boolean, message: String, bot_info: Hash }
  def test_connection
    case provider
    when "telegram"
      test_telegram_connection
    when "vk"
      test_vk_connection
    when "maxim"
      test_maxim_connection
    else
      { success: false, message: "Unknown provider: #{provider}" }
    end
  end

  # Get webhook URL for this channel
  def webhook_url
    host = Rails.application.config.action_mailer.default_url_options[:host] || "localhost:3000"
    protocol = Rails.env.production? ? "https" : "http"
    "#{protocol}://#{host}/webhooks/#{provider}/#{id}"
  end

  # Send a message from the bot to a specific user/chat
  # @param chat_id [String] User or chat ID to send message to
  # @param text [String] Message text to send
  # @param target_type [Symbol] :user (direct message) or :chat (group chat/channel)
  # @return [Hash] { success: Boolean, message: String, details: Hash }
  def send_message(chat_id:, text:, target_type: :user)
    return { success: false, message: "Channel is not active" } unless active?
    return { success: false, message: "Message text cannot be blank" } if text.blank?
    return { success: false, message: "Chat ID cannot be blank" } if chat_id.blank?

    case provider
    when "telegram"
      send_telegram_message(chat_id: chat_id, text: text)
    when "vk"
      send_vk_message(chat_id: chat_id, text: text)
    when "maxim"
      send_maxim_message(chat_id: chat_id, text: text, target_type: target_type)
    else
      { success: false, message: "Unknown provider: #{provider}" }
    end
  end

  private

  def validate_provider_settings
    case provider
    when "telegram"
      validate_telegram_settings
    when "vk"
      validate_vk_settings
    when "maxim"
      validate_maxim_settings
    end
  end

  def validate_connection_mode_for_provider
    # Only Telegram and Max support polling mode
    return unless polling? && !telegram? && !maxim?

    errors.add(:connection_mode, "polling mode is only available for Telegram and Max")
  end

  def validate_telegram_settings
    return if settings["bot_token"].present?

    errors.add(:settings, "must include bot_token for Telegram")
  end

  def validate_vk_settings
    errors.add(:settings, "must include access_token for VK") if settings["access_token"].blank?
    return if settings["secret_key"].present?

    errors.add(:settings, "must include secret_key for VK")
  end

  def validate_maxim_settings
    return if settings["api_key"].present?

    errors.add(:settings, "must include api_key for Max messenger")
  end

  # Test Telegram bot token via getMe API call
  def test_telegram_connection
    return { success: false, message: "Bot token not configured" } if settings["bot_token"].blank?

    require "net/http"
    require "json"

    uri = URI("https://api.telegram.org/bot#{settings['bot_token']}/getMe")
    response = Net::HTTP.get_response(uri)
    result = JSON.parse(response.body)

    if result["ok"]
      bot_username = result.dig("result", "username")
      bot_first_name = result.dig("result", "first_name")
      update_columns(
        external_identifier: bot_username,
        last_delivery_status: "connected",
        last_inbound_at: Time.current
      )
      {
        success: true,
        message: "Successfully connected to @#{bot_username}",
        bot_info: { username: bot_username, first_name: bot_first_name }
      }
    else
      update_columns(last_outbound_error: result["description"])
      { success: false, message: result["description"] || "Connection failed" }
    end
  rescue StandardError => e
    update_columns(last_outbound_error: e.message)
    { success: false, message: "Connection error: #{e.message}" }
  end

  # Test VK connection via callback API
  def test_vk_connection
    return { success: false, message: "Access token not configured" } if settings["access_token"].blank?

    require "net/http"
    require "json"

    uri = URI("https://api.vk.com/method/groups.getById")
    uri.query = URI.encode_www_form(
      access_token: settings["access_token"],
      v: "5.131"
    )

    response = Net::HTTP.get_response(uri)
    result = JSON.parse(response.body)

    if result["response"]
      group_id = result.dig("response", 0, "id")
      group_name = result.dig("response", 0, "name")
      update_columns(
        external_identifier: "group_#{group_id}",
        last_delivery_status: "connected",
        last_inbound_at: Time.current
      )
      {
        success: true,
        message: "Successfully connected to #{group_name}",
        bot_info: { group_id: group_id, group_name: group_name }
      }
    else
      error_msg = result.dig("error", "error_msg") || "Connection failed"
      update_columns(last_outbound_error: error_msg)
      { success: false, message: error_msg }
    end
  rescue StandardError => e
    update_columns(last_outbound_error: e.message)
    { success: false, message: "Connection error: #{e.message}" }
  end

  # Test Max messenger connection via GET /me
  def test_maxim_connection
    return { success: false, message: "API key not configured" } if settings["api_key"].blank?

    require "net/http"
    require "json"

    uri = URI("https://platform-api.max.ru/me")
    req = Net::HTTP::Get.new(uri)
    req["Authorization"] = settings["api_key"]

    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = true
    response = http.request(req)
    result = JSON.parse(response.body)

    if result["user_id"]
      bot_username = result["username"]
      bot_name = result["first_name"] || result["name"]
      update_columns(
        external_identifier: bot_username,
        last_delivery_status: "connected",
        last_inbound_at: Time.current
      )
      {
        success: true,
        message: "Successfully connected to @#{bot_username}",
        bot_info: { username: bot_username, name: bot_name }
      }
    else
      error_msg = result["message"] || "Connection failed"
      update_columns(last_outbound_error: error_msg)
      { success: false, message: error_msg }
    end
  rescue StandardError => e
    update_columns(last_outbound_error: e.message)
    { success: false, message: "Connection error: #{e.message}" }
  end

  # Send message via Telegram Bot API
  def send_telegram_message(chat_id:, text:)
    return { success: false, message: "Bot token not configured" } if settings["bot_token"].blank?

    require "net/http"
    require "json"

    uri = URI("https://api.telegram.org/bot#{settings['bot_token']}/sendMessage")
    params = { chat_id: chat_id, text: text }

    response = Net::HTTP.post_form(uri, params)
    result = JSON.parse(response.body)

    if result["ok"]
      update_columns(
        last_delivery_status: "delivered",
        last_delivery_at: Time.current
      )
      {
        success: true,
        message: "Message sent successfully",
        details: result["result"]
      }
    else
      update_columns(last_outbound_error: result["description"])
      { success: false, message: result["description"] || "Failed to send message" }
    end
  rescue StandardError => e
    update_columns(last_outbound_error: e.message)
    { success: false, message: "Error sending message: #{e.message}" }
  end

  # Send message via VK API
  def send_vk_message(chat_id:, text:)
    return { success: false, message: "Access token not configured" } if settings["access_token"].blank?

    require "net/http"
    require "json"

    uri = URI("https://api.vk.com/method/messages.send")
    params = {
      access_token: settings["access_token"],
      v: "5.131",
      user_id: chat_id,
      message: text,
      random_id: Random.rand(2**31)
    }

    response = Net::HTTP.post_form(uri, params)
    result = JSON.parse(response.body)

    if result["response"]
      update_columns(
        last_delivery_status: "delivered",
        last_delivery_at: Time.current
      )
      {
        success: true,
        message: "Message sent successfully",
        details: { message_id: result["response"] }
      }
    else
      error_msg = result.dig("error", "error_msg") || "Failed to send message"
      update_columns(last_outbound_error: error_msg)
      { success: false, message: error_msg }
    end
  rescue StandardError => e
    update_columns(last_outbound_error: e.message)
    { success: false, message: "Error sending message: #{e.message}" }
  end

  # Send message via Max Messenger API
  # For direct user messages: POST /messages?user_id=<id>
  # For group chats/channels:  POST /messages?chat_id=<id>
  def send_maxim_message(chat_id:, text:, target_type: :user)
    return { success: false, message: "API key not configured" } if settings["api_key"].blank?

    require "net/http"
    require "json"

    uri = URI("https://platform-api.max.ru/messages")
    # Use chat_id param for group chats/channels, user_id param for direct user messages
    param_name = target_type == :chat ? :chat_id : :user_id
    uri.query = URI.encode_www_form(param_name => chat_id)

    req = Net::HTTP::Post.new(uri)
    req["Authorization"] = settings["api_key"]
    req["Content-Type"] = "application/json"
    req.body = { text: text }.to_json

    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = true
    response = http.request(req)
    result = JSON.parse(response.body)

    if response.code.to_i == 200 && result["message"]
      update_columns(
        last_delivery_status: "delivered",
        last_delivery_at: Time.current
      )
      {
        success: true,
        message: "Message sent successfully",
        details: result["message"]
      }
    else
      error_msg = result["message"] || result["error"] || "Failed to send message (HTTP #{response.code})"
      error_detail = "HTTP #{response.code}: #{response.body.truncate(300)}"
      update_columns(last_outbound_error: error_detail)
      { success: false, message: "#{error_msg} — #{error_detail}" }
    end
  rescue StandardError => e
    update_columns(last_outbound_error: e.message)
    { success: false, message: "Error sending message: #{e.message}" }
  end

  # Register webhook subscription with Max API
  # @param webhook_url [String] HTTPS URL to receive webhook events
  # @return [Hash] { success: Boolean, message: String }
  def register_maxim_webhook(webhook_url)
    return { success: false, message: "API key not configured" } if settings["api_key"].blank?

    require "net/http"
    require "json"

    uri = URI("https://platform-api.max.ru/subscriptions")
    req = Net::HTTP::Post.new(uri)
    req["Authorization"] = settings["api_key"]
    req["Content-Type"] = "application/json"
    req.body = {
      url: webhook_url,
      update_types: %w[message_created bot_started],
      secret: settings["api_key"]
    }.to_json

    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = true
    response = http.request(req)
    result = JSON.parse(response.body)

    if result["success"]
      { success: true, message: "Webhook registered successfully" }
    else
      { success: false, message: result["message"] || "Failed to register webhook" }
    end
  rescue StandardError => e
    { success: false, message: "Error registering webhook: #{e.message}" }
  end

  # Delete webhook subscription from Max API (switch to polling or deactivation)
  # @return [Hash] { success: Boolean, message: String }
  def delete_maxim_webhook
    return { success: false, message: "API key not configured" } if settings["api_key"].blank?

    require "net/http"
    require "json"

    uri = URI("https://platform-api.max.ru/subscriptions")
    req = Net::HTTP::Delete.new(uri)
    req["Authorization"] = settings["api_key"]

    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = true
    response = http.request(req)
    result = JSON.parse(response.body)

    if result["success"]
      { success: true, message: "Webhook deleted successfully" }
    else
      { success: false, message: result["message"] || "Failed to delete webhook" }
    end
  rescue StandardError => e
    { success: false, message: "Error deleting webhook: #{e.message}" }
  end
end
