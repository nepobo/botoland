class KnowledgeBaseRevision < ApplicationRecord
  belongs_to :ai_agent
  has_many :chatbot_versions, dependent: :nullify

  enum :status, { pending: 0, indexed: 1, failed: 2 }

  validates :version_number, presence: true, uniqueness: { scope: :ai_agent_id }
end
