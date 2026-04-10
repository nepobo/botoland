class Chatbot < ApplicationRecord
  belongs_to :workspace
  belongs_to :active_version, class_name: "ChatbotVersion", optional: true
  belongs_to :published_version, class_name: "ChatbotVersion", optional: true

  has_many :knowledge_base_revisions, dependent: :destroy
  has_many :chatbot_versions, dependent: :destroy
  has_many :chatbot_documents, dependent: :destroy
  has_many :chatbot_channels, dependent: :destroy
  has_many :conversations, dependent: :destroy
  has_many :usage_events, dependent: :destroy

  enum :status, { draft: 0, test: 1, published: 2, archived: 3 }
  enum :logging_mode, { full_logging: 0, masked_logging: 1, logging_disabled: 2 }

  validates :name, :slug, presence: true
  validates :slug, uniqueness: { scope: :workspace_id }

  def active_knowledge_base_revision
    active_version&.knowledge_base_revision || knowledge_base_revisions.order(version_number: :desc).first
  end
end
