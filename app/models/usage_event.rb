class UsageEvent < ApplicationRecord
  belongs_to :chatbot
  belongs_to :conversation, optional: true

  validates :provider, :model, :source_channel, :occurred_at, presence: true
end
