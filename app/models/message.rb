class Message < ApplicationRecord
  belongs_to :conversation

  enum :role, { system: 0, user: 1, assistant: 2, tool: 3 }

  validates :role, :content, presence: true
end
