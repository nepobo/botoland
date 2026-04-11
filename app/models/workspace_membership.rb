class WorkspaceMembership < ApplicationRecord
  belongs_to :workspace
  belongs_to :user

  enum :role, { operator: 0, workspace_admin: 1, owner: 2 }

  validates :role, presence: true
  validates :user_id, uniqueness: { scope: :workspace_id }
end
