# RAG retrieval service for finding relevant document chunks
module Rag
  class RetrievalService
    attr_reader :chatbot, :provider

    # @param chatbot [Chatbot] The chatbot to retrieve documents for
    def initialize(chatbot)
      @chatbot = chatbot
      @provider = build_provider
    end

    # Retrieve relevant document chunks for a query
    # @param query [String] The user's query
    # @param limit [Integer] Maximum number of chunks to retrieve
    # @return [Array<ChatbotDocumentChunk>] Relevant chunks sorted by relevance
    def retrieve(query, limit: 5)
      return [] unless chatbot_has_documents?
      return [] unless provider&.embeddings_supported?

      query_embedding = generate_query_embedding(query)
      return [] unless query_embedding

      find_similar_chunks(query_embedding, limit)
    end

    # Build context from retrieved chunks
    # @param chunks [Array<ChatbotDocumentChunk>]
    # @return [String] Formatted context for the prompt
    def build_context(chunks)
      return "" if chunks.empty?

      context_parts = chunks.map.with_index do |chunk, _index|
        doc_name = chunk.chatbot_document.filename
        "Document: #{doc_name}\n#{chunk.content}"
      end

      "Context from knowledge base:\n\n#{context_parts.join("\n\n---\n\n")}"
    end

    # Get RAG statistics for the chatbot
    # @return [Hash]
    def statistics
      {
        total_documents: documents_scope.count,
        total_chunks: total_chunk_count,
        indexed_chunks: indexed_chunk_count,
        pending_documents: pending_document_count
      }
    end

    private

    def build_provider
      return nil unless chatbot.ai_provider && chatbot.ai_model

      AiProviders::ConnectionRegistry.resolve(
        provider: chatbot.ai_provider,
        model: chatbot.ai_model
      )
    rescue StandardError => e
      Rails.logger.error("Failed to build AI provider: #{e.message}")
      nil
    end

    def chatbot_has_documents?
      documents_scope.exists?
    end

    def generate_query_embedding(query)
      result = provider.generate_embeddings(query)
      result[:embedding]
    rescue StandardError => e
      Rails.logger.error("Failed to generate query embedding: #{e.message}")
      nil
    end

    def find_similar_chunks(query_embedding, limit)
      # Use neighbor gem to find nearest neighbors by cosine distance
      ChatbotDocumentChunk
        .joins(:chatbot_document)
        .where(chatbot_documents: { knowledge_base_id: chatbot.knowledge_base_id })
        .where.not(embedding: nil)
        .nearest_neighbors(:embedding, query_embedding, distance: "cosine")
        .limit(limit)
        .to_a
    rescue StandardError => e
      Rails.logger.error("Failed to retrieve similar chunks: #{e.message}")
      []
    end

    def total_chunk_count
      ChatbotDocumentChunk
        .joins(:chatbot_document)
        .where(chatbot_documents: { knowledge_base_id: chatbot.knowledge_base_id })
        .count
    end

    def indexed_chunk_count
      ChatbotDocumentChunk
        .joins(:chatbot_document)
        .where(chatbot_documents: { knowledge_base_id: chatbot.knowledge_base_id })
        .where.not(embedding: nil)
        .count
    end

    def pending_document_count
      documents_scope.where(extraction_status: :pending).count
    end

    def documents_scope
      return ChatbotDocument.none unless chatbot.knowledge_base_id

      chatbot.knowledge_base_documents
    end
  end
end
