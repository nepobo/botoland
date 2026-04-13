# Process incoming Max message and send AI-generated reply
class ProcessMaxMessageJob < ApplicationJob
  queue_as :default

  def perform(conversation_id:, message_text:, max_message_id: nil)
    _max_message_id = max_message_id
    conversation = Conversation.find_by(id: conversation_id)
    if conversation&.chatbot_channel
      ChannelMessageAuditLogger.log(
        channel: conversation.chatbot_channel,
        action: "channel_message.max.job_started",
        conversation: conversation,
        metadata: {
          max_message_id: max_message_id,
          message_text: message_text
        }
      )
    end

    process_incoming_message(conversation_id: conversation_id, message_text: message_text)
  rescue StandardError => e
    if conversation&.chatbot_channel
      ChannelMessageAuditLogger.log(
        channel: conversation.chatbot_channel,
        action: "channel_message.max.job_error",
        conversation: conversation,
        metadata: { error: e.message }
      )
    end
    Rails.logger.error("ProcessMaxMessageJob failed: #{e.message}")
  end

  private

  def process_incoming_message(conversation_id:, message_text:)
    conversation = Conversation.includes(:chatbot, :chatbot_channel).find(conversation_id)
    chatbot = conversation.chatbot
    channel = conversation.chatbot_channel
    return if channel.blank?
    return unless channel.can_receive_messages?

    result = ChatService.new(chatbot: chatbot, conversation: conversation).generate_response(
      content: message_text,
      use_rag: true
    )

    # Extract reply text from assistant_message object or content key
    reply_text = if result[:assistant_message].respond_to?(:content)
      result[:assistant_message].content
    elsif result[:assistant_message].is_a?(Hash)
      result[:assistant_message][:content]
    else
      result[:content]
    end

    ChannelMessageAuditLogger.log(
      channel: channel,
      action: "channel_message.max.ai_response_generated",
      conversation: conversation,
      metadata: {
        ai_provider: chatbot.ai_provider,
        ai_model: chatbot.ai_model,
        reply_text: reply_text
      }
    )
    return if reply_text.blank?

    delivery = channel.send_message(chat_id: conversation.external_user_id, text: reply_text)
    channel.update_column(:last_inbound_at, Time.current)

    ChannelMessageAuditLogger.log(
      channel: channel,
      action: delivery[:success] ? "channel_message.max.reply_sent" : "channel_message.max.reply_failed",
      conversation: conversation,
      metadata: {
        delivery_message: delivery[:message],
        chat_id: conversation.external_user_id,
        reply_text: reply_text
      }
    )

    return if delivery[:success]

    channel.update_column(:last_outbound_error, delivery[:message])
  end
end
