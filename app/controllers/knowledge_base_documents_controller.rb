class KnowledgeBaseDocumentsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_workspace
  before_action :set_knowledge_base
  before_action :set_document, only: %i[show destroy reindex]
  before_action :authorize_knowledge_base_update

  def show
    @chunks = @document.chatbot_document_chunks.order(:position).limit(20)
  end

  def new
    @document = @knowledge_base.chatbot_documents.build
  end

  def create
    uploaded_file = params[:file]

    unless uploaded_file.present?
      @document = @knowledge_base.chatbot_documents.build
      @document.errors.add(:base, t("documents.errors.no_file"))
      render :new, status: :unprocessable_content
      return
    end

    begin
      content = uploaded_file.read

      if content.bytesize > 5.megabytes
        @document = @knowledge_base.chatbot_documents.build
        @document.errors.add(:base, t("documents.errors.file_too_large"))
        render :new, status: :unprocessable_content
        return
      end

      if [Encoding::ASCII_8BIT, Encoding::BINARY].include?(content.encoding)
        content.force_encoding(Encoding::UTF_8)
        unless content.valid_encoding?
          content.force_encoding(Encoding::Windows_1251)
          content = content.encode(Encoding::UTF_8, invalid: :replace, undef: :replace, replace: "")
        end
      elsif content.encoding != Encoding::UTF_8
        content = content.encode(Encoding::UTF_8, invalid: :replace, undef: :replace, replace: "")
      end

      @document = @knowledge_base.chatbot_documents.build(
        filename: uploaded_file.original_filename,
        content_text: content.strip,
        file_size_bytes: content.bytesize,
        extraction_status: :processed,
        chatbot: @knowledge_base.chatbots.first
      )

      if @document.save
        redirect_to workspace_knowledge_base_path(@workspace, @knowledge_base), notice: t("documents.upload_success")
      else
        render :new, status: :unprocessable_content
      end
    rescue StandardError => e
      @document = @knowledge_base.chatbot_documents.build
      @document.errors.add(:base, t("documents.errors.upload_failed", error: e.message))
      render :new, status: :unprocessable_content
    end
  end

  def destroy
    @document.destroy
    redirect_to workspace_knowledge_base_path(@workspace, @knowledge_base), notice: t("documents.delete_success")
  end

  def reindex
    ProcessDocumentJob.perform_later(@document.id)
    redirect_to workspace_knowledge_base_path(@workspace, @knowledge_base), notice: t("documents.reindex_started")
  end

  private

  def set_workspace
    @workspace = Workspace.find(params[:workspace_id])
    authorize @workspace, :show?
  end

  def set_knowledge_base
    @knowledge_base = @workspace.knowledge_bases.find(params[:knowledge_base_id])
  end

  def set_document
    @document = @knowledge_base.chatbot_documents.find(params[:id])
  end

  def authorize_knowledge_base_update
    authorize @knowledge_base, :update?
  end
end
