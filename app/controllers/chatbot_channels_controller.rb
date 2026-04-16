# Manage messaging platform channels for chatbots
class ChatbotChannelsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_workspace_and_chatbot, except: [:workspace_index]
  before_action :set_workspace_only, only: [:workspace_index]
  before_action :set_channel,
                only: %i[show edit update destroy test_connection activate block send_message lookup_max_chats]
  before_action :authorize_workspace

  # GET /workspaces/:workspace_id/channels
  def workspace_index
    @channels = ChatbotChannel.joins(:ai_agent)
                              .where(ai_agents: { workspace_id: @workspace.id })
                              .includes(:ai_agent)
                              .order(created_at: :desc)
    @ai_agents = @workspace.ai_agents.order(:name)
  end

  # GET /workspaces/:workspace_id/chatbots/:ai_agent_id/channels
  def index
    @channels = @ai_agent.chatbot_channels.order(created_at: :desc)
  end

  # GET /workspaces/:workspace_id/chatbots/:ai_agent_id/channels/:id
  def show
    @webhook_url = @channel.webhook_url
    @recent_conversations = @channel.conversations.order(last_message_at: :desc).limit(10)
  end

  # GET /workspaces/:workspace_id/chatbots/:ai_agent_id/channels/new
  def new
    @channel = @ai_agent.chatbot_channels.build
  end

  # GET /workspaces/:workspace_id/chatbots/:ai_agent_id/channels/:id/edit
  def edit; end

  # POST /workspaces/:workspace_id/chatbots/:ai_agent_id/channels
  def create
    @channel = @ai_agent.chatbot_channels.build(channel_params)

    if @channel.save
      # Log channel creation
      AuditLog.create!(
        workspace: @workspace,
        user: current_user,
        action: "chatbot_channel.created",
        auditable: @channel,
        occurred_at: Time.current,
        metadata: { provider: @channel.provider, ai_agent_id: @ai_agent.id }
      )

      redirect_to workspace_ai_agent_channel_path(@workspace, @ai_agent, @channel), notice: t("channels.create_success")
    else
      render :new, status: :unprocessable_content
    end
  end

  # PATCH /workspaces/:workspace_id/chatbots/:ai_agent_id/channels/:id
  def update
    if @channel.update(channel_params)
      # Log channel update
      AuditLog.create!(
        workspace: @workspace,
        user: current_user,
        action: "chatbot_channel.updated",
        auditable: @channel,
        occurred_at: Time.current,
        metadata: { provider: @channel.provider }
      )

      redirect_to workspace_ai_agent_channel_path(@workspace, @ai_agent, @channel), notice: t("channels.update_success")
    else
      render :edit, status: :unprocessable_content
    end
  end

  # DELETE /workspaces/:workspace_id/chatbots/:ai_agent_id/channels/:id
  def destroy
    # Log before destruction
    AuditLog.create!(
      workspace: @workspace,
      user: current_user,
      action: "chatbot_channel.deleted",
      auditable: @channel,
      occurred_at: Time.current,
      metadata: { provider: @channel.provider, ai_agent_id: @ai_agent.id }
    )

    @channel.destroy!
    redirect_to workspace_ai_agent_channels_path(@workspace, @ai_agent), notice: t("channels.delete_success")
  end

  # POST /workspaces/:workspace_id/chatbots/:ai_agent_id/channels/:id/test_connection
  def test_connection
    result = @channel.test_connection

    if result[:success]
      flash[:notice] = result[:message]
    else
      flash[:alert] = result[:message]
    end

    redirect_to workspace_ai_agent_channel_path(@workspace, @ai_agent, @channel)
  end

  # POST /workspaces/:workspace_id/chatbots/:ai_agent_id/channels/:id/activate
  def activate
    if @channel.activate!
      AuditLog.create!(
        workspace: @workspace,
        user: current_user,
        action: "chatbot_channel.activated",
        auditable: @channel,
        occurred_at: Time.current,
        metadata: { provider: @channel.provider }
      )
      redirect_to workspace_ai_agent_channel_path(@workspace, @ai_agent, @channel),
                  notice: t("channels.activated_success")
    else
      error_details = @channel.errors.full_messages.join(", ")
      alert_msg = t("channels.activate_failed")
      alert_msg += ": #{error_details}" if error_details.present?
      redirect_to workspace_ai_agent_channel_path(@workspace, @ai_agent, @channel), alert: alert_msg
    end
  end

  # POST /workspaces/:workspace_id/chatbots/:ai_agent_id/channels/:id/block
  def block
    if @channel.block!
      AuditLog.create!(
        workspace: @workspace,
        user: current_user,
        action: "chatbot_channel.blocked",
        auditable: @channel,
        occurred_at: Time.current,
        metadata: { provider: @channel.provider }
      )
      redirect_to workspace_ai_agent_channel_path(@workspace, @ai_agent, @channel),
                  notice: t("channels.blocked_success")
    else
      redirect_to workspace_ai_agent_channel_path(@workspace, @ai_agent, @channel), alert: t("channels.block_failed")
    end
  end

  # POST /workspaces/:workspace_id/chatbots/:ai_agent_id/channels/:id/send_message
  def send_message
    chat_id = params[:chat_id].presence || @channel.outbound_channel_name.presence || @channel.external_identifier
    text = params[:message_text]
    # For Max channels: "chat" = group chat/channel (chat_id param), "user" = direct DM (user_id param)
    target_type = params[:target_type] == "chat" ? :chat : :user

    result = @channel.send_message(chat_id: chat_id, text: text, target_type: target_type)

    if result[:success]
      flash[:notice] = result[:message]
    else
      flash[:alert] = result[:message]
    end

    redirect_to workspace_ai_agent_channel_path(@workspace, @ai_agent, @channel)
  end

  # GET /workspaces/:workspace_id/chatbots/:ai_agent_id/channels/:id/lookup_max_chats
  # Proxies GET /chats from the Max API and returns matching chats as JSON.
  # Used by the edit form to resolve a channel name/title to its numeric chat_id.
  def lookup_max_chats
    return render json: { error: "Not a Max channel" }, status: :unprocessable_content unless @channel.maxim?

    api_key = @channel.settings["api_key"]
    return render json: { error: "API key not configured" }, status: :unprocessable_content if api_key.blank?

    require "net/http"
    require "json"

    chats = []
    marker = nil

    # Paginate through all chats (max 100 per call) until no more marker
    loop do
      uri = URI("https://platform-api.max.ru/chats")
      query = { count: 100 }
      query[:marker] = marker if marker
      uri.query = URI.encode_www_form(query)

      req = Net::HTTP::Get.new(uri)
      req["Authorization"] = api_key

      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = true
      http.open_timeout = 10
      http.read_timeout = 15

      response = http.request(req)
      result = JSON.parse(response.body)

      page_chats = result["chats"] || []
      chats.concat(page_chats)

      marker = result["marker"]
      break if marker.nil? || page_chats.empty?
    end

    # Return only the fields needed by the UI
    formatted = chats.map do |c|
      {
        chat_id: c["chat_id"],
        title: c["title"].presence || "(no title)",
        type: c["type"],
        status: c["status"],
        participants_count: c["participants_count"],
        is_public: c["is_public"]
      }
    end.sort_by { |c| c[:title].downcase }

    render json: { chats: formatted }
  rescue StandardError => e
    Rails.logger.error "lookup_max_chats failed: #{e.message}"
    render json: { error: e.message }, status: :internal_server_error
  end

  private

  def set_workspace_only
    @workspace = Workspace.find(params[:id])
  end

  def set_workspace_and_chatbot
    @workspace = Workspace.find(params[:workspace_id])
    @ai_agent = @workspace.ai_agents.find(params[:ai_agent_id])
  end

  def set_channel
    @channel = @ai_agent.chatbot_channels.find(params[:id])
  end

  def authorize_workspace
    authorize @workspace, :update?
  end

  def channel_params
    params.require(:chatbot_channel).permit(
      :provider,
      :name,
      :outbound_channel_name,
      :inbound_channel_name,
      :connection_mode,
      settings: {}
    )
  end
end
