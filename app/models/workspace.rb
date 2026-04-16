class Workspace < ApplicationRecord
  belongs_to :owner, class_name: "User", inverse_of: :owned_workspaces

  has_many :workspace_memberships, dependent: :destroy
  has_many :members, through: :workspace_memberships, source: :user
  has_many :ai_agents, dependent: :destroy
  has_many :knowledge_bases, dependent: :destroy
  has_many :audit_logs, dependent: :destroy

  validates :name, :slug, presence: true
  validates :slug, uniqueness: true

  scope :active, -> { where(active: true) }
  scope :inactive, -> { where(active: false) }

  after_create :ensure_owner_membership!

  private

  def ensure_owner_membership!
    workspace_memberships.find_or_create_by!(user: owner) do |membership|
      membership.role = :owner
    end
  end
end
