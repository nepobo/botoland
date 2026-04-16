class ChatbotVersion < ApplicationRecord
  belongs_to :ai_agent
  belongs_to :knowledge_base_revision, optional: true
  belongs_to :user

  validates :version_number, :change_reason, presence: true
  validates :version_number, uniqueness: { scope: :ai_agent_id }
  validates :system_prompt, length: { maximum: 20_000 }

  def creator
    user
  end
end
