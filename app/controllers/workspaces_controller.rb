class WorkspacesController < ApplicationController
  before_action :authenticate_user!
  before_action :set_workspace, only: %i[show edit update destroy]
  before_action :authorize_workspace, only: %i[show edit update destroy]

  def index
    @workspaces = policy_scope(Workspace).includes(:owner, :ai_agents)
  end

  def show
    @ai_agents = @workspace.ai_agents.order(created_at: :desc)
    @knowledge_bases = @workspace.knowledge_bases.includes(:ai_agents, :chatbot_documents).order(created_at: :desc)
    @members = @workspace.workspace_memberships.includes(:user)
    @channels = ChatbotChannel.joins(:ai_agent).where(ai_agents: { workspace_id: @workspace.id }).includes(:ai_agent).order(created_at: :desc)
    @stats = Statistics::TokenUsageAggregator.for_workspace(@workspace)
  end

  def new
    @workspace = Workspace.new
    authorize @workspace
  end

  def edit; end

  def create
    @workspace = Workspace.new(workspace_params)
    @workspace.owner = current_user
    authorize @workspace

    if @workspace.save
      redirect_to @workspace, notice: "Workspace created successfully."
    else
      render :new, status: :unprocessable_content
    end
  end

  def update
    if @workspace.update(workspace_params)
      redirect_to @workspace, notice: "Workspace updated successfully."
    else
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    @workspace.destroy
    redirect_to workspaces_url, notice: "Workspace deleted successfully."
  end

  private

  def set_workspace
    @workspace = Workspace.find(params[:id])
  end

  def authorize_workspace
    authorize @workspace
  end

  def workspace_params
    params.expect(workspace: %i[name slug])
  end
end
