# Process incoming Telegram message and send AI-generated reply
class ProcessTelegramMessageJob < ApplicationJob
  queue_as :default

  def perform(conversation_id:, message_text:, update_id: nil)
    _update_id = update_id
    conversation = Conversation.find_by(id: conversation_id)
    if conversation&.chatbot_channel
      inbound_name = conversation.chatbot_channel.inbound_channel_name.present? ? conversation.chatbot_channel.inbound_channel_name : "not configured"
      puts "[ProcessTelegramMessageJob] Job started for #{inbound_name}, message: #{message_text.truncate(50)}"
      
      ChannelMessageAuditLogger.log(
        channel: conversation.chatbot_channel,
        action: "channel_message.telegram.job_started",
        conversation: conversation,
        metadata: {
          update_id: update_id,
          message_text: message_text,
          inbound_channel: inbound_name
        }
      )
    end

    process_incoming_message(conversation_id: conversation_id, message_text: message_text)
  rescue StandardError => e
    if conversation&.chatbot_channel
      inbound_name = conversation.chatbot_channel.inbound_channel_name.present? ? conversation.chatbot_channel.inbound_channel_name : "not configured"
      puts "[ProcessTelegramMessageJob] ✗ Job error: #{e.message}"
      
      ChannelMessageAuditLogger.log(
        channel: conversation.chatbot_channel,
        action: "channel_message.telegram.job_error",
        conversation: conversation,
        metadata: { 
          error: e.message,
          inbound_channel: inbound_name
        }
      )
    end
    Rails.logger.error("ProcessTelegramMessageJob failed: #{e.message}")
  end

  private

  def process_incoming_message(conversation_id:, message_text:)
    conversation = Conversation.includes(:ai_agent, :chatbot_channel).find(conversation_id)
    ai_agent = conversation.ai_agent
    channel = conversation.chatbot_channel
    
    outbound_name = channel.outbound_channel_name.present? ? channel.outbound_channel_name : "not configured"
    inbound_name = channel.inbound_channel_name.present? ? channel.inbound_channel_name : "not configured"
    
    puts "[ProcessTelegramMessageJob] Processing message from #{inbound_name}"
    puts "[ProcessTelegramMessageJob]   Outbound to: #{outbound_name}"
    puts "[ProcessTelegramMessageJob]   Message: #{message_text.truncate(50)}"
    
    return if channel.blank?
    return unless channel.can_receive_messages?

    puts "[ProcessTelegramMessageJob]   Calling ChatService with #{ai_agent.ai_provider}/#{ai_agent.ai_model}..."
    result = ChatService.new(ai_agent: ai_agent, conversation: conversation).generate_response(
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

    puts "[ProcessTelegramMessageJob]   ✓ Reply generated: #{reply_text.truncate(50)}"

    ChannelMessageAuditLogger.log(
      channel: channel,
      action: "channel_message.telegram.ai_response_generated",
      conversation: conversation,
      metadata: {
        ai_provider: ai_agent.ai_provider,
        ai_model: ai_agent.ai_model,
        reply_text: reply_text,
        inbound_channel: inbound_name,
        outbound_channel: outbound_name
      }
    )
    return if reply_text.blank?

    puts "[ProcessTelegramMessageJob]   Sending reply to #{outbound_name}..."
    delivery = channel.send_message(chat_id: conversation.external_user_id, text: reply_text)
    channel.update_column(:last_inbound_at, Time.current)

    ChannelMessageAuditLogger.log(
      channel: channel,
      action: delivery[:success] ? "channel_message.telegram.reply_sent" : "channel_message.telegram.reply_failed",
      conversation: conversation,
      metadata: {
        delivery_message: delivery[:message],
        chat_id: conversation.external_user_id,
        reply_text: reply_text,
        inbound_channel: inbound_name,
        outbound_channel: outbound_name
      }
    )

    if delivery[:success]
      puts "[ProcessTelegramMessageJob]   ✓ Reply sent successfully to #{outbound_name}"
    else
      puts "[ProcessTelegramMessageJob]   ✗ Reply failed: #{delivery[:message]}"
    end

    return if delivery[:success]

    channel.update_column(:last_outbound_error, delivery[:message])
  end
end
