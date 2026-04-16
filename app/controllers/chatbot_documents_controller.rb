class ChatbotDocumentsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_workspace_and_chatbot
  before_action :set_document, only: %i[show destroy reindex]
  before_action :authorize_document_management

  def index
    @documents = @ai_agent.chatbot_documents.order(created_at: :desc).page(params[:page])
    @stats = document_stats
  end

  def show
    @chunks = @document.chatbot_document_chunks.order(:position).limit(20)
  end

  def new
    @document = @ai_agent.chatbot_documents.build
  end

  def create
    uploaded_file = params[:file]

    unless uploaded_file.present?
      @document = @ai_agent.chatbot_documents.build
      @document.errors.add(:base, t("documents.errors.no_file"))
      render :new, status: :unprocessable_content
      return
    end

    # Read text file content
    begin
      content = uploaded_file.read

      # Validate file size (5MB max)
      if content.bytesize > 5.megabytes
        @document = @ai_agent.chatbot_documents.build
        @document.errors.add(:base, t("documents.errors.file_too_large"))
        render :new, status: :unprocessable_content
        return
      end

      # Handle encoding - try to detect and convert to UTF-8
      if [Encoding::ASCII_8BIT, Encoding::BINARY].include?(content.encoding)
        # Try UTF-8 first
        content.force_encoding(Encoding::UTF_8)
        unless content.valid_encoding?
          # If UTF-8 is invalid, try Windows-1251 (common for Russian)
          content.force_encoding(Encoding::Windows_1251)
          content = content.encode(Encoding::UTF_8, invalid: :replace, undef: :replace, replace: "")
        end
      elsif content.encoding != Encoding::UTF_8
        content = content.encode(Encoding::UTF_8, invalid: :replace, undef: :replace, replace: "")
      end

      # Build document - save text directly without processing
      @document = @ai_agent.chatbot_documents.build(
        filename: uploaded_file.original_filename,
        content_text: content.strip,
        file_size_bytes: content.bytesize,
        extraction_status: :processed
      )

      if @document.save
        redirect_to workspace_ai_agent_documents_path(@workspace, @ai_agent),
                    notice: t("documents.upload_success")
      else
        render :new, status: :unprocessable_content
      end
    rescue StandardError => e
      @document = @ai_agent.chatbot_documents.build
      @document.errors.add(:base, t("documents.errors.upload_failed", error: e.message))
      render :new, status: :unprocessable_content
    end
  end

  def destroy
    @document.destroy
    redirect_to workspace_ai_agent_documents_path(@workspace, @ai_agent),
                notice: t("documents.delete_success")
  end

  def reindex
    # Trigger reindexing
    ProcessDocumentJob.perform_later(@document.id)
    redirect_to workspace_ai_agent_documents_path(@workspace, @ai_agent),
                notice: I18n.t("documents.reindex_started")
  end

  private

  def set_workspace_and_chatbot
    @workspace = Workspace.find(params[:workspace_id])
    @ai_agent = @workspace.ai_agents.find(params[:ai_agent_id])
  end

  def set_document
    @document = @ai_agent.chatbot_documents.find(params[:id])
  end

  def authorize_document_management
    authorize @ai_agent, :manage_documents?
  end

  def document_params
    params.expect(chatbot_document: %i[filename content_text])
  end

  def document_stats
    {
      total: @ai_agent.chatbot_documents.count,
      pending: @ai_agent.chatbot_documents.where(extraction_status: :pending).count,
      processed: @ai_agent.chatbot_documents.where(extraction_status: :processed).count,
      failed: @ai_agent.chatbot_documents.where(extraction_status: :failed).count,
      total_size: @ai_agent.chatbot_documents.sum(:file_size_bytes)
    }
  end
end
