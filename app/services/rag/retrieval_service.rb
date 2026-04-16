# RAG retrieval service for finding relevant document chunks
module Rag
  class RetrievalService
    attr_reader :ai_agent, :provider

    # @param chatbot [AiAgent] The chatbot to retrieve documents for
    def initialize(chatbot)
      @ai_agent = chatbot

      Rails.logger.info(
        "[AI_DEBUG][RAG] initialize ai_agent_id=#{ai_agent.id.inspect} " \
        "ai_agent_name=#{ai_agent.name.inspect} knowledge_base_id=#{ai_agent.knowledge_base_id.inspect} " \
        "provider=#{ai_agent.ai_provider.inspect} model=#{ai_agent.ai_model.inspect}"
      )

      @provider = build_provider
    end

    # Retrieve relevant document chunks for a query
    # @param query [String] The user's query
    # @param limit [Integer] Maximum number of chunks to retrieve
    # @return [Array<ChatbotDocumentChunk>] Relevant chunks sorted by relevance
    def retrieve(query, limit: 5)
      unless ai_agent_has_documents?
        Rails.logger.info(
          "[AI_DEBUG][RAG] retrieve skipped ai_agent_id=#{ai_agent.id.inspect} " \
          "knowledge_base_id=#{ai_agent.knowledge_base_id.inspect} reason=no_documents"
        )
        return []
      end

      total_documents = documents_scope.count
      total_chunks = total_chunk_count
      indexed_chunks = indexed_chunk_count
      query_terms = extract_query_terms(query)
      use_vector_search = provider&.embeddings_supported? && indexed_chunks.positive?

      Rails.logger.info(
        "[AI_DEBUG][RAG] retrieve ai_agent_id=#{ai_agent.id.inspect} " \
        "knowledge_base_id=#{ai_agent.knowledge_base_id.inspect} limit=#{limit} " \
        "documents=#{total_documents} total_chunks=#{total_chunks} indexed_chunks=#{indexed_chunks} " \
        "vector_available=#{use_vector_search} query=#{query.to_s.truncate(120).inspect} " \
        "terms=#{query_terms.join(',')}"
      )

      if use_vector_search
        query_embedding = generate_query_embedding(query)
        if query_embedding
          chunks = find_similar_chunks(query_embedding, limit)
          Rails.logger.info(
            "[AI_DEBUG][RAG] retrieve vector ai_agent_id=#{ai_agent.id.inspect} " \
            "chunks=#{chunks.size} chunk_ids=#{chunks.map(&:id).join(',')}"
          )
          return chunks if chunks.any?
        end
      end

      chunks = find_keyword_chunks(query, limit)
      Rails.logger.info(
        "[AI_DEBUG][RAG] retrieve keyword ai_agent_id=#{ai_agent.id.inspect} " \
        "chunks=#{chunks.size} chunk_ids=#{chunks.map(&:id).join(',')}"
      )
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
      return nil unless ai_agent.ai_provider && ai_agent.ai_model

      AiProviders::ConnectionRegistry.resolve(
        provider: ai_agent.ai_provider,
        model: ai_agent.ai_model,
        ai_agent: ai_agent
      )
    rescue StandardError => e
      Rails.logger.error(
        "[AI_DEBUG][RAG] failed to build AI provider ai_agent_id=#{ai_agent.id.inspect} " \
        "provider=#{ai_agent.ai_provider.inspect} model=#{ai_agent.ai_model.inspect} " \
        "error=#{e.class}: #{e.message}"
      )
      nil
    end

    def ai_agent_has_documents?
      documents_scope.exists?
    end

    def generate_query_embedding(query)
      result = provider.generate_embeddings(query)
      embedding = result[:embedding]

      Rails.logger.info(
        "[AI_DEBUG][RAG] query_embedding ai_agent_id=#{ai_agent.id.inspect} " \
        "embedding_size=#{embedding.respond_to?(:size) ? embedding.size : 'unknown'}"
      )

      embedding
    rescue StandardError => e
      Rails.logger.error(
        "[AI_DEBUG][RAG] failed to generate query embedding ai_agent_id=#{ai_agent.id.inspect} " \
        "error=#{e.class}: #{e.message}"
      )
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

      if terms.empty?
        fallback_chunks = chunks_scope.limit(limit).to_a
        Rails.logger.info(
          "[AI_DEBUG][RAG] keyword empty_terms ai_agent_id=#{ai_agent.id.inspect} " \
          "fallback_chunk_ids=#{fallback_chunks.map(&:id).join(',')}"
        )
        return fallback_chunks
      end

      conditions = terms.map { "chatbot_document_chunks.content ILIKE ?" }.join(" OR ")
      values = terms.map { |term| "%#{ActiveRecord::Base.sanitize_sql_like(term)}%" }

      candidates = chunks_scope.where([conditions, *values]).to_a
      ranked = candidates
               .sort_by { |chunk| -keyword_match_score(chunk.content, terms) }
               .first(limit)

      Rails.logger.info(
        "[AI_DEBUG][RAG] keyword candidates ai_agent_id=#{ai_agent.id.inspect} " \
        "terms=#{terms.join(',')} candidates=#{candidates.size} ranked=#{ranked.size}"
      )

      return ranked if ranked.any?

      # Hard fallback for providers without embeddings (e.g., DeepSeek):
      # still include knowledge base context in the prompt.
      fallback_chunks = chunks_scope.order(created_at: :desc).limit(limit).to_a
      Rails.logger.warn(
        "[AI_DEBUG][RAG] keyword fallback_recent_chunks ai_agent_id=#{ai_agent.id.inspect} " \
        "chunk_ids=#{fallback_chunks.map(&:id).join(',')}"
      )
      fallback_chunks
    rescue StandardError => e
      Rails.logger.error(
        "[AI_DEBUG][RAG] failed to retrieve chunks by keywords ai_agent_id=#{ai_agent.id.inspect} " \
        "error=#{e.class}: #{e.message}"
      )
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
      return ChatbotDocument.none unless ai_agent.knowledge_base_id

      ai_agent.knowledge_base_documents
    end

    def chunks_scope
      ChatbotDocumentChunk
        .joins(:chatbot_document)
        .where(chatbot_documents: { knowledge_base_id: ai_agent.knowledge_base_id })
    end
  end
end
