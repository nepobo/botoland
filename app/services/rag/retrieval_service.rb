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

      if vector_search_available?
        query_embedding = generate_query_embedding(query)
        if query_embedding
          chunks = find_similar_chunks(query_embedding, limit)
          Rails.logger.info("RAG retrieval mode=vector chatbot_id=#{chatbot.id} chunks=#{chunks.size}")
          return chunks if chunks.any?
        end
      end

      chunks = find_keyword_chunks(query, limit)
      Rails.logger.info("RAG retrieval mode=keyword chatbot_id=#{chatbot.id} chunks=#{chunks.size}")
      chunks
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

    # Build fallback context directly from source documents when chunks are unavailable
    # @param limit [Integer] Maximum number of documents
    # @param snippet_size [Integer] Maximum number of characters per document
    # @return [String]
    def build_document_fallback_context(limit: 3, snippet_size: 1500)
      docs = documents_scope.order(updated_at: :desc).limit(limit)
      return "" if docs.empty?

      context_parts = docs.map do |doc|
        snippet = doc.content_text.to_s.strip.first(snippet_size)
        "Document: #{doc.filename}\n#{snippet}"
      end

      "Context from knowledge base (document fallback):\n\n#{context_parts.join("\n\n---\n\n")}"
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

    def vector_search_available?
      provider&.embeddings_supported? && indexed_chunk_count.positive?
    end

    def find_similar_chunks(query_embedding, limit)
      # Use neighbor gem to find nearest neighbors by cosine distance
      chunks_scope
        .where.not(embedding: nil)
        .nearest_neighbors(:embedding, query_embedding, distance: "cosine")
        .limit(limit)
        .to_a
    rescue StandardError => e
      Rails.logger.error("Failed to retrieve similar chunks: #{e.message}")
      []
    end

    def find_keyword_chunks(query, limit)
      terms = extract_query_terms(query)
      return chunks_scope.limit(limit).to_a if terms.empty?

      conditions = terms.map { "chatbot_document_chunks.content ILIKE ?" }.join(" OR ")
      values = terms.map { |term| "%#{ActiveRecord::Base.sanitize_sql_like(term)}%" }

      candidates = chunks_scope.where([conditions, *values]).to_a
      ranked = candidates
               .sort_by { |chunk| -keyword_match_score(chunk.content, terms) }
               .first(limit)

      return ranked if ranked.any?

      # Hard fallback for providers without embeddings (e.g., DeepSeek):
      # still include knowledge base context in the prompt.
      chunks_scope.order(created_at: :desc).limit(limit).to_a
    rescue StandardError => e
      Rails.logger.error("Failed to retrieve chunks by keywords: #{e.message}")
      []
    end

    def extract_query_terms(query)
      query
        .to_s
        .downcase
        .scan(/[[:alnum:]]+/)
        .uniq
        .reject { |term| term.length < 3 }
        .first(12)
    end

    def keyword_match_score(content, terms)
      normalized = content.to_s.downcase
      terms.sum { |term| normalized.scan(term).size }
    end

    def total_chunk_count
      chunks_scope.count
    end

    def indexed_chunk_count
      chunks_scope.where.not(embedding: nil).count
    end

    def pending_document_count
      documents_scope.where(extraction_status: :pending).count
    end

    def documents_scope
      return ChatbotDocument.none unless chatbot.knowledge_base_id

      chatbot.knowledge_base_documents
    end

    def chunks_scope
      ChatbotDocumentChunk
        .joins(:chatbot_document)
        .where(chatbot_documents: { knowledge_base_id: chatbot.knowledge_base_id })
    end
  end
end
