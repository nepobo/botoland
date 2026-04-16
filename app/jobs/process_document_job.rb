# Background job to process document: extract text, chunk, and generate embeddings
class ProcessDocumentJob < ApplicationJob
  queue_as :default

  retry_on StandardError, wait: :polynomially_longer, attempts: 3

  # @param document_id [Integer] ID of the ChatbotDocument to process
  def perform(document_id)
    document = ChatbotDocument.find(document_id)
    logger.info("Processing document #{document.id}: #{document.filename}")

    # Mark as processing (if we add this status later)
    document.update!(extraction_status: :pending)

    # Step 1: Chunk the document
    chunks_data = chunk_document(document)
    logger.info("Created #{chunks_data.size} chunks for document #{document.id}")

    # Step 2: Create chunks in database
    create_chunks(document, chunks_data)

    # Step 3: Generate embeddings for each chunk
    generate_embeddings(document)

    # Step 4: Mark as processed
    document.update!(extraction_status: :processed)
    logger.info("Successfully processed document #{document.id}")
  rescue StandardError => e
    logger.error("Failed to process document #{document_id}: #{e.message}")
    logger.error(e.backtrace.join("\n"))

    document&.update(extraction_status: :failed, metadata: { error: e.message })
    raise
  end

  private

  def chunk_document(document)
    Rag::DocumentChunker.new.chunk(
      text: document.content_text,
      chunk_size: 1000,
      chunk_overlap: 200
    )
  end

  def create_chunks(document, chunks_data)
    # Delete existing chunks
    document.chatbot_document_chunks.destroy_all

    # Create new chunks
    chunks_data.each_with_index do |chunk_text, index|
      document.chatbot_document_chunks.create!(
        content: chunk_text,
        position: index,
        token_count: estimate_tokens(chunk_text)
      )
    end
  end

  def generate_embeddings(document)
    ai_agent = document.ai_agent
    if ai_agent.nil? && document.knowledge_base
      # Prefer agents whose provider supports embeddings (e.g. OpenAI, Gemini)
      # so that knowledge base documents get properly indexed for vector search.
      candidates = document.knowledge_base.ai_agents
                           .where.not(ai_provider: [nil, ""])
                           .where.not(ai_model: [nil, ""])
      ai_agent = candidates.find { |a| AiProviders::ProviderFactory.embeddings_supported?(a.ai_provider) } ||
                 candidates.first
    end
    return unless ai_agent && ai_agent.ai_provider && ai_agent.ai_model

    # Build AI provider for embeddings
    provider = build_ai_provider(ai_agent)
    return unless provider&.embeddings_supported?

    # Generate embeddings for each chunk
    document.chatbot_document_chunks.find_each do |chunk|
      embedding = provider.generate_embeddings(chunk.content)
      chunk.update!(embedding: embedding[:embedding])
      logger.info("Generated embedding for chunk #{chunk.id}")
    end
  end

  def build_ai_provider(ai_agent)
    AiProviders::ConnectionRegistry.resolve(
      provider: ai_agent.ai_provider,
      model: ai_agent.ai_model
    )
  rescue StandardError => e
    logger.error("Failed to build AI provider: #{e.message}")
    nil
  end

  def estimate_tokens(text)
    (text.length / 4.0).ceil
  end
end
