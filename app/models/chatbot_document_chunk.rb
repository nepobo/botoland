# Document chunk with vector embedding for RAG.
#
# Usage:
#   # Create chunk with embedding
#   chunk.update(embedding: [0.1, 0.2, ...])  # 1536 dimensions
#
#   # Find nearest neighbors
#   ChatbotDocumentChunk.nearest_neighbors(:embedding, query_vector, distance: "cosine").limit(5)
#   chunk.nearest_neighbors(:embedding, distance: "cosine").first(5)
#
class ChatbotDocumentChunk < ApplicationRecord
  belongs_to :chatbot_document

  has_neighbors :embedding

  validates :position, :content, presence: true
  validates :position, uniqueness: { scope: :chatbot_document_id }
end
