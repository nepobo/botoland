class KnowledgeBasesController < ApplicationController
  before_action :authenticate_user!
  before_action :set_workspace
  before_action :set_knowledge_base, only: %i[show edit update destroy]

  def index
    @knowledge_bases = policy_scope(@workspace.knowledge_bases).includes(:ai_agents,
                                                                         :chatbot_documents).order(created_at: :desc)
    authorize KnowledgeBase.new(workspace: @workspace), :show?
  end

  def show
    authorize @knowledge_base
    @documents = @knowledge_base.chatbot_documents.order(created_at: :desc).page(params[:page])
    @stats = knowledge_base_stats(@knowledge_base)
  end

  def new
    @knowledge_base = @workspace.knowledge_bases.build
    authorize @knowledge_base
  end

  def edit
    authorize @knowledge_base
  end

  def create
    @knowledge_base = @workspace.knowledge_bases.build(knowledge_base_params)
    authorize @knowledge_base

    if @knowledge_base.save
      redirect_to workspace_knowledge_base_path(@workspace, @knowledge_base),
                  notice: t("knowledge_bases.create_success")
    else
      render :new, status: :unprocessable_content
    end
  end

  def update
    authorize @knowledge_base

    if @knowledge_base.update(knowledge_base_params)
      redirect_to workspace_knowledge_base_path(@workspace, @knowledge_base),
                  notice: t("knowledge_bases.update_success")
    else
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    authorize @knowledge_base
    @knowledge_base.destroy
    redirect_to workspace_knowledge_bases_path(@workspace), notice: t("knowledge_bases.delete_success")
  end

  private

  def set_workspace
    @workspace = Workspace.find(params[:workspace_id])
    authorize @workspace, :show?
  end

  def set_knowledge_base
    @knowledge_base = @workspace.knowledge_bases.find(params[:id])
  end

  def knowledge_base_params
    params.expect(knowledge_base: %i[name slug description])
  end

  def knowledge_base_stats(knowledge_base)
    {
      total: knowledge_base.chatbot_documents.count,
      processed: knowledge_base.chatbot_documents.where(extraction_status: :processed).count,
      pending: knowledge_base.chatbot_documents.where(extraction_status: :pending).count,
      failed: knowledge_base.chatbot_documents.where(extraction_status: :failed).count,
      total_size: knowledge_base.chatbot_documents.sum(:file_size_bytes)
    }
  end
end
