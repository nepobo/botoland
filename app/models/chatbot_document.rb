class ChatbotDocument < ApplicationRecord
  belongs_to :chatbot
  has_many :chatbot_document_chunks, dependent: :destroy

  enum :extraction_status, { pending: 0, processed: 1, failed: 2 }

  validates :filename, :content_text, :file_size_bytes, presence: true
  validates :file_size_bytes, numericality: { greater_than: 0, less_than_or_equal_to: 5.megabytes }
  validate :content_text_within_limit

  private

  def content_text_within_limit
    return if content_text.blank? || content_text.bytesize <= 5.megabytes

    errors.add(:content_text, "must be 5 MB or smaller")
  end
end
