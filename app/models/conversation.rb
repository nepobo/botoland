class Conversation < ApplicationRecord
  belongs_to :chatbot
  belongs_to :chatbot_channel, optional: true
  has_many :messages, dependent: :destroy
  has_many :usage_events, dependent: :nullify

  validates :external_user_id, :started_at, presence: true
end
