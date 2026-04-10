class AuditLog < ApplicationRecord
  belongs_to :workspace
  belongs_to :user, optional: true

  validates :action, :occurred_at, presence: true
end
