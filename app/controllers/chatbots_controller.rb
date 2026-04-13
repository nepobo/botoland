class ChatbotsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_workspace
  before_action :set_chatbot, only: %i[show edit update destroy publish unpublish]
  before_action :authorize_chatbot, only: %i[show edit update destroy publish unpublish]

  def index
    @chatbots = @workspace.chatbots.order(created_at: :desc)
  end

  def show
    @stats = Statistics::TokenUsageAggregator.for_chatbot(@chatbot)
    @knowledge_base = @chatbot.knowledge_base
    @channels = @chatbot.chatbot_channels.order(created_at: :desc)
    @versions = @chatbot.chatbot_versions.order(version_number: :desc).limit(10)
    @rag_stats = Rag::RetrievalService.new(@chatbot).statistics
  end

  def new
    @chatbot = @workspace.chatbots.build
    @knowledge_bases = @workspace.knowledge_bases.order(:name)
    @provider_options = AiAgentConnection.selectable_provider_options
    @unavailable_providers = AiAgentConnection.unavailable_provider_infos
    @provider_models = build_provider_models_hash
    authorize @chatbot
  end

  def edit
    @knowledge_bases = @workspace.knowledge_bases.order(:name)
    @provider_options = AiAgentConnection.selectable_provider_options
    @unavailable_providers = AiAgentConnection.unavailable_provider_infos
    @provider_models = build_provider_models_hash
  end

  def create
    @chatbot = @workspace.chatbots.build(chatbot_params)
    @knowledge_bases = @workspace.knowledge_bases.order(:name)
    @provider_options = AiAgentConnection.selectable_provider_options
    @unavailable_providers = AiAgentConnection.unavailable_provider_infos
    @provider_models = build_provider_models_hash
    authorize @chatbot

    if @chatbot.save
      # Create initial version
      version = @chatbot.chatbot_versions.create!(
        user: current_user,
        version_number: 1,
        system_prompt: @chatbot.active_version&.system_prompt || "You are a helpful assistant.",
        model_settings: { temperature: 0.7, max_tokens: 1000 },
        change_reason: "Initial version",
        active: true
      )
      @chatbot.update(active_version: version)

      redirect_to [@workspace, @chatbot], notice: "Chatbot created successfully."
    else
      render :new, status: :unprocessable_content
    end
  end

  def update
    @knowledge_bases = @workspace.knowledge_bases.order(:name)
    @provider_options = AiAgentConnection.selectable_provider_options
    @unavailable_providers = AiAgentConnection.unavailable_provider_infos

    if @chatbot.update(chatbot_params)
      redirect_to [@workspace, @chatbot], notice: "Chatbot updated successfully."
    else
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    @chatbot.destroy
    redirect_to workspace_chatbots_url(@workspace), notice: "Chatbot deleted successfully."
  end

  def publish
    if @chatbot.update(status: :published)
      redirect_to [@workspace, @chatbot], notice: "Chatbot published successfully."
    else
      redirect_to [@workspace, @chatbot],
                  alert: "Failed to publish chatbot: #{@chatbot.errors.full_messages.join(', ')}"
    end
  end

  def unpublish
    if @chatbot.update(status: :test)
      redirect_to [@workspace, @chatbot], notice: "Chatbot unpublished successfully."
    else
      redirect_to [@workspace, @chatbot], alert: "Failed to unpublish chatbot."
    end
  end

  private

  def set_workspace
    @workspace = Workspace.find(params[:workspace_id])
    authorize @workspace, :show?
  end

  def set_chatbot
    @chatbot = @workspace.chatbots.find(params[:id])
  end

  def authorize_chatbot
    authorize @chatbot
  end

  def chatbot_params
    params.expect(
      chatbot: %i[name slug description ai_provider ai_model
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
