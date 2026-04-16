class AiAgent < ApplicationRecord
  belongs_to :workspace
  belongs_to :knowledge_base, optional: true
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
  validate :knowledge_base_belongs_to_workspace

  before_validation :normalize_provider_model

  before_destroy :clear_version_references

  def active_knowledge_base_revision
    active_version&.knowledge_base_revision || knowledge_base_revisions.order(version_number: :desc).first
  end

  # Returns true when the agent is ready to receive test chat messages.
  # Requires an active status (test or published) and configured provider + model.
  def chat_ready?
    (test? || published?) && ai_provider.present? && ai_model.present?
  end

  def knowledge_base_documents
    return ChatbotDocument.none unless knowledge_base

    knowledge_base.chatbot_documents
  end

  private

  def knowledge_base_belongs_to_workspace
    return if knowledge_base.blank? || knowledge_base.workspace_id == workspace_id

    errors.add(:knowledge_base, "must belong to the same workspace")
  end

  def normalize_provider_model
    return if ai_provider.blank?

    self.ai_model = AiProviders::ProviderFactory.normalize_model(ai_provider, ai_model)
  end

  def clear_version_references
    update_columns(active_version_id: nil, published_version_id: nil)
  end
end
