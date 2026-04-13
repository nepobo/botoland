# Chat orchestration service
# Handles message generation with RAG, logging modes, and token tracking
class ChatService
  attr_reader :chatbot, :conversation, :provider, :rag_service

  def initialize(chatbot:, conversation:)
    @chatbot = chatbot
    @conversation = conversation
    @provider = build_provider
    @rag_service = Rag::RetrievalService.new(chatbot)
  end

  # Generate a response for a user message
  # @param content [String] User message content
  # @param use_rag [Boolean] Whether to use RAG for context
  # @param debug_prompt [Boolean] Whether to include prompt debug output
  # @return [Hash] { content:, usage: }
  def generate_response(content:, use_rag: true, debug_prompt: false)
    # Check if bot is accessible
    raise "Bot is not available" unless chatbot_accessible?

    # Create user message
    user_message = create_message(role: :user, content: content)

    # Build messages array for AI
    messages = build_messages_array(content, use_rag: use_rag)
    debug_prompt_text = debug_prompt ? format_debug_prompt(messages) : nil

    # Generate AI response
    response = provider.generate(messages: messages, settings: model_settings)

    # Create assistant message
    assistant_message = create_message(
      role: :assistant,
      content: response[:content],
      token_count: response[:output_tokens]
    )

    # Record usage
    usage = record_usage(
      input_tokens: response[:input_tokens],
      output_tokens: response[:output_tokens],
      model: response[:model]
    )

    {
      content: response[:content],
      usage: usage,
      user_message: user_message,
      assistant_message: assistant_message,
      debug_prompt: debug_prompt_text
    }
  rescue StandardError => e
    Rails.logger.error("Chat generation failed: #{e.message}")
    Rails.logger.error(e.backtrace.join("\n"))
    raise
  end

  # Stream a response for a user message
  # @param content [String] User message content
  # @param use_rag [Boolean] Whether to use RAG for context
  # @param debug_prompt [Boolean] Whether to include prompt debug output
  # @yield [String] Each chunk of the response
  # @return [Hash] { content:, usage: }
  def stream_response(content:, use_rag: true, debug_prompt: false, &)
    raise "Bot is not available" unless chatbot_accessible?

    # Create user message
    user_message = create_message(role: :user, content: content)

    # Build messages array
    messages = build_messages_array(content, use_rag: use_rag)
    debug_prompt_text = debug_prompt ? format_debug_prompt(messages) : nil

    # Stream AI response
    response = provider.stream(messages: messages, settings: model_settings, &)

    # Create assistant message
    assistant_message = create_message(
      role: :assistant,
      content: response[:content],
      token_count: response[:output_tokens]
    )

    # Record usage
    usage = record_usage(
      input_tokens: response[:input_tokens],
      output_tokens: response[:output_tokens],
      model: response[:model]
    )

    {
      content: response[:content],
      usage: usage,
      user_message: user_message,
      assistant_message: assistant_message,
      debug_prompt: debug_prompt_text
    }
  rescue StandardError => e
    Rails.logger.error("Chat streaming failed: #{e.message}")
    raise
  end

  private

  def chatbot_accessible?
    # In test mode, bot is only available in personal cabinet
    # In published mode, bot is available everywhere
    chatbot.test? || chatbot.published?
  end

  def build_provider
    AiProviders::ConnectionRegistry.resolve(
      provider: chatbot.ai_provider,
      model: chatbot.ai_model
    )
  end

  def model_settings
    active_version = chatbot.active_version
    return {} unless active_version

    active_version.model_settings.symbolize_keys
  end

  def system_prompt
    active_version = chatbot.active_version
    return "You are a helpful assistant." unless active_version

    active_version.system_prompt
  end

  def build_messages_array(user_content, use_rag:)
    messages = []

    # System message
    messages << { role: "system", content: system_prompt }

    # RAG context if enabled
    if use_rag
      rag_context = build_rag_context(user_content)
      messages << { role: "system", content: rag_context } if rag_context.present?
    end

    # Recent conversation history (last 10 messages)
    recent_messages = conversation.messages.order(created_at: :desc).limit(10).reverse
    recent_messages.each do |msg|
      messages << {
        role: msg.role,
        content: msg.content
      }
    end

    # Current user message
    messages << { role: "user", content: user_content }

    messages
  end

  def build_rag_context(query)
    chunks = rag_service.retrieve(query, limit: 5)
    return rag_service.build_document_fallback_context(limit: 3) if chunks.empty?

    rag_service.build_context(chunks)
  end

  def format_debug_prompt(messages)
    messages.map.with_index(1) do |msg, index|
      "#{index}. [#{msg[:role]}]\n#{msg[:content]}"
    end.join("\n\n")
  end

  def create_message(role:, content:, token_count: 0)
    # Apply logging mode
    stored_content, redacted_content = apply_logging_mode(content)

    Message.create!(
      conversation: conversation,
      role: role,
      content: stored_content,
      redacted_content: redacted_content,
      token_count: token_count,
      metadata: { logging_mode: chatbot.logging_mode }
    )
  end

  def apply_logging_mode(content)
    case chatbot.logging_mode.to_sym
    when :full_logging
      [content, nil]
    when :masked_logging
      redacted = mask_sensitive_data(content)
      [redacted, redacted]
    when :logging_disabled
      ["[Content not stored due to logging policy]", nil]
    else
      [content, nil]
    end
  end

  def mask_sensitive_data(content)
    # Simple masking for demo - in production use proper PII detection
    content
      .gsub(/\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b/i, "[EMAIL]")
      .gsub(/\b\d{3}[-.]?\d{3}[-.]?\d{4}\b/, "[PHONE]")
      .gsub(/\b\d{4}[-\s]?\d{4}[-\s]?\d{4}[-\s]?\d{4}\b/, "[CARD]")
  end

  def record_usage(input_tokens:, output_tokens:, model:)
    UsageEvent.create!(
      chatbot: chatbot,
      conversation: conversation,
      provider: chatbot.ai_provider,
      model: model,
      source_channel: conversation.chatbot_channel&.provider || "test_console",
      input_tokens: input_tokens,
      output_tokens: output_tokens,
      total_tokens: input_tokens + output_tokens,
      occurred_at: Time.current
    )
  end
end
