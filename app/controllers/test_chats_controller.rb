class TestChatsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_workspace
  before_action :set_chatbot
  before_action :authorize_chatbot
  before_action :set_or_create_conversation

  def show
    Rails.logger.info(
      "[AI_DEBUG][TestChatsController] show workspace_id=#{@workspace.id.inspect} " \
      "ai_agent_id=#{@ai_agent.id.inspect} ai_agent_name=#{@ai_agent.name.inspect} " \
      "provider=#{@ai_agent.ai_provider.inspect} model=#{@ai_agent.ai_model.inspect} " \
      "conversation_id=#{@conversation.id.inspect}"
    )

    @messages = @conversation.messages.order(created_at: :asc).limit(100)
    @rag_stats = Rag::RetrievalService.new(@ai_agent).statistics

    # Debug info: show masked credentials and API version
    return unless @ai_agent.ai_provider.present?

    credentials = AiProviders::ProviderFactory.credentials(@ai_agent.ai_provider)
    @masked_api_key = mask_credential(credentials[:api_key])

    # Get provider metadata including API version
    begin
      provider = AiProviders::ConnectionRegistry.resolve(
        provider: @ai_agent.ai_provider,
        model: @ai_agent.ai_model
      )
      @provider_metadata = provider.metadata
    rescue StandardError => e
      @provider_metadata = { error: e.message }
    end
  end

  def send_message
    content = params[:content]
    use_rag = params[:use_rag] == "1"

    Rails.logger.info(
      "[AI_DEBUG][TestChatsController] send_message workspace_id=#{@workspace.id.inspect} " \
      "ai_agent_id=#{@ai_agent.id.inspect} conversation_id=#{@conversation.id.inspect} " \
      "use_rag=#{use_rag} content_preview=#{content.to_s.truncate(120).inspect}"
    )

    if content.blank?
      respond_to do |format|
        format.turbo_stream do
          render turbo_stream: turbo_stream.update("chat-errors", partial: "test_chats/error", locals: { error: "Message cannot be empty" }),
                 status: :unprocessable_content
        end
        format.json { render json: { error: "Message cannot be empty" }, status: :unprocessable_content }
      end
      return
    end

    chat_service = ChatService.new(ai_agent: @ai_agent, conversation: @conversation)

    begin
      result = chat_service.generate_response(content: content, use_rag: use_rag, debug_prompt: use_rag)

      @user_message = result[:user_message]
      @assistant_message = result[:assistant_message]
      @usage = result[:usage]
      @debug_prompt = use_rag ? result[:debug_prompt] : nil

      respond_to do |format|
        format.turbo_stream
        format.json do
          render json: {
            user_message: {
              id: result[:user_message].id,
              content: result[:user_message].content,
              role: result[:user_message].role,
              created_at: result[:user_message].created_at
            },
            assistant_message: {
              id: result[:assistant_message].id,
              content: result[:assistant_message].content,
              role: result[:assistant_message].role,
              created_at: result[:assistant_message].created_at
            },
            usage: {
              input_tokens: result[:usage].input_tokens,
              output_tokens: result[:usage].output_tokens,
              total_tokens: result[:usage].total_tokens
            }
          }
        end
      end
    rescue StandardError => e
      Rails.logger.error("Test chat error: #{e.message}")
      respond_to do |format|
        format.turbo_stream do
          render turbo_stream: turbo_stream.update("chat-errors", partial: "test_chats/error", locals: { error: e.message }),
                 status: :internal_server_error
        end
        format.json { render json: { error: e.message }, status: :internal_server_error }
      end
    end
  end

  def stream_message
    content = params[:content]
    use_rag = params[:use_rag] == "1"

    return render json: { error: "Message cannot be empty" }, status: :unprocessable_content if content.blank?

    response.headers["Content-Type"] = "text/event-stream"
    response.headers["Cache-Control"] = "no-cache"
    response.headers["X-Accel-Buffering"] = "no"

    chat_service = ChatService.new(ai_agent: @ai_agent, conversation: @conversation)

    begin
      sse = SSE.new(response.stream, event: "message")

      result = chat_service.stream_response(content: content, use_rag: use_rag, debug_prompt: use_rag) do |chunk|
        sse.write({ chunk: chunk }, event: "chunk")
      end

      sse.write({
                  user_message_id: result[:user_message].id,
                  assistant_message_id: result[:assistant_message].id,
                  usage: {
                    input_tokens: result[:usage].input_tokens,
                    output_tokens: result[:usage].output_tokens,
                    total_tokens: result[:usage].total_tokens
                  }
                }, event: "done")
    rescue StandardError => e
      sse.write({ error: e.message }, event: "error")
    ensure
      sse.close
    end
  end

  def clear_history
    @conversation.messages.destroy_all
    redirect_to workspace_ai_agent_test_chat_path(@workspace, @ai_agent),
                notice: "Chat history cleared."
  end

  private

  def set_workspace
    @workspace = Workspace.find(params[:workspace_id])
    authorize @workspace, :show?
  end

  def set_chatbot
    @ai_agent = @workspace.ai_agents.find(params[:ai_agent_id])

    Rails.logger.info(
      "[AI_DEBUG][TestChatsController] set_chatbot workspace_id=#{@workspace.id.inspect} " \
      "requested_ai_agent_id=#{params[:ai_agent_id].inspect} selected_ai_agent_id=#{@ai_agent.id.inspect} " \
      "selected_ai_agent_name=#{@ai_agent.name.inspect} provider=#{@ai_agent.ai_provider.inspect} " \
      "model=#{@ai_agent.ai_model.inspect}"
    )
  end

  def authorize_chatbot
    authorize @ai_agent, :show?
  end

  def set_or_create_conversation
    # Find or create a test conversation for this user and chatbot
    @conversation = @ai_agent.conversations.find_or_create_by!(
      external_user_id: "test_user_#{current_user.id}",
      chatbot_channel: nil,
      started_at: Time.current
    )
  end

  def mask_credential(value)
    return "not configured" if value.blank?

    value_str = value.to_s
    return value_str if value_str.length < 10

    "#{value_str[0..5]}...#{value_str[-4..-1]} (length: #{value_str.length})"
  end

  # Simple Server-Sent Events helper
  class SSE
    def initialize(stream, options = {})
      @stream = stream
      @options = options
    end

    def write(data, options = {})
      event = options[:event] || @options[:event]
      @stream.write("event: #{event}\n") if event
      @stream.write("data: #{data.to_json}\n\n")
    end

    def close
      @stream.close
    end
  end
end
