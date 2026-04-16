# Centralized logger for channel message processing events.
class ChannelMessageAuditLogger
  MAX_PREVIEW_LENGTH = 500

  class << self
    # Persist an audit event without breaking the message flow.
    # @param channel [ChatbotChannel]
    # @param action [String]
    # @param conversation [Conversation, nil]
    # @param metadata [Hash]
    def log(channel:, action:, conversation: nil, metadata: {})
      return if channel.blank?

      workspace = channel.ai_agent&.workspace
      return if workspace.blank?

      normalized_metadata = (metadata || {}).deep_stringify_keys
      normalized_metadata["provider"] ||= channel.provider
      normalized_metadata["ai_agent_id"] ||= channel.ai_agent_id
      normalized_metadata["channel_id"] ||= channel.id
      normalized_metadata["conversation_id"] ||= conversation&.id
      normalized_metadata["external_user_id"] ||= conversation&.external_user_id

      if normalized_metadata["message_text"].present?
        normalized_metadata["message_preview"] = truncate_text(normalized_metadata["message_text"])
        normalized_metadata.delete("message_text")
      end

      if normalized_metadata["reply_text"].present?
        normalized_metadata["reply_preview"] = truncate_text(normalized_metadata["reply_text"])
        normalized_metadata.delete("reply_text")
      end

      AuditLog.create!(
        workspace: workspace,
        user: nil,
        auditable: channel,
        action: action,
        occurred_at: Time.current,
        metadata: normalized_metadata
      )
    rescue StandardError => e
      Rails.logger.error("ChannelMessageAuditLogger failed: #{e.message}")
    end

    private

    def truncate_text(text)
      text.to_s.mb_chars.limit(MAX_PREVIEW_LENGTH).to_s
    end
  end
end
