class ChatbotsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_workspace
  before_action :set_chatbot, only: %i[show edit update destroy publish unpublish]
  before_action :authorize_chatbot, only: %i[show edit update destroy publish unpublish]

  def index
    @ai_agents = @workspace.ai_agents.order(created_at: :desc)
  end

  def show
    @stats = Statistics::TokenUsageAggregator.for_ai_agent(@ai_agent)
    @knowledge_base = @ai_agent.knowledge_base
    @channels = @ai_agent.chatbot_channels.order(created_at: :desc)
    @versions = @ai_agent.chatbot_versions.order(version_number: :desc).limit(10)
    @rag_stats = Rag::RetrievalService.new(@ai_agent).statistics
  end

  def new
    @ai_agent = @workspace.ai_agents.build
    @knowledge_bases = @workspace.knowledge_bases.order(:name)
    @provider_options = AiAgentConnection.selectable_provider_options
    @unavailable_providers = AiAgentConnection.unavailable_provider_infos
    @provider_models = build_provider_models_hash
    authorize @ai_agent
  end

  def edit
    @knowledge_bases = @workspace.knowledge_bases.order(:name)
    @provider_options = AiAgentConnection.selectable_provider_options
    @unavailable_providers = AiAgentConnection.unavailable_provider_infos
    @provider_models = build_provider_models_hash
  end

  def create
    @ai_agent = @workspace.ai_agents.build(ai_agent_params)
    @knowledge_bases = @workspace.knowledge_bases.order(:name)
    @provider_options = AiAgentConnection.selectable_provider_options
    @unavailable_providers = AiAgentConnection.unavailable_provider_infos
    @provider_models = build_provider_models_hash
    authorize @ai_agent

    if @ai_agent.save
      # Create initial version
      version = @ai_agent.chatbot_versions.create!(
        user: current_user,
        version_number: 1,
        system_prompt: @ai_agent.active_version&.system_prompt || "You are a helpful assistant.",
        model_settings: { temperature: 0.7, max_tokens: 1000 },
        change_reason: "Initial version",
        active: true
      )
      @ai_agent.update(active_version: version)

      redirect_to [@workspace, @ai_agent], notice: "AiAgent created successfully."
    else
      render :new, status: :unprocessable_content
    end
  end

  def update
    @knowledge_bases = @workspace.knowledge_bases.order(:name)
    @provider_options = AiAgentConnection.selectable_provider_options
    @unavailable_providers = AiAgentConnection.unavailable_provider_infos

    if @ai_agent.update(ai_agent_params)
      redirect_to [@workspace, @ai_agent], notice: "AiAgent updated successfully."
    else
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    @ai_agent.destroy
    redirect_to workspace_ai_agents_url(@workspace), notice: "AiAgent deleted successfully."
  end

  def publish
    if @ai_agent.update(status: :published)
      redirect_to [@workspace, @ai_agent], notice: "AiAgent published successfully."
    else
      redirect_to [@workspace, @ai_agent],
                  alert: "Failed to publish AI agent: #{@ai_agent.errors.full_messages.join(', ')}"
    end
  end

  def unpublish
    if @ai_agent.update(status: :test)
      redirect_to [@workspace, @ai_agent], notice: "AiAgent unpublished successfully."
    else
      redirect_to [@workspace, @ai_agent], alert: "Failed to unpublish AI agent."
    end
  end

  private

  def set_workspace
    @workspace = Workspace.find(params[:workspace_id])
    authorize @workspace, :show?
  end

  def set_chatbot
    @ai_agent = @workspace.ai_agents.find(params[:id])
  end

  def authorize_chatbot
    authorize @ai_agent
  end

  def ai_agent_params
    params.expect(
      ai_agent: %i[name slug description ai_provider ai_model
                   status logging_mode knowledge_base_id]
    )
  end

  def build_provider_models_hash
    # Build a hash of provider => [models] for frontend model selection
    AiProviders::ProviderFactory.supported_providers.each_with_object({}) do |provider, hash|
      hash[provider] = AiProviders::ProviderFactory.popular_models(provider)
    end.to_json
  end
end
