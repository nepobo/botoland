class ChatbotChannel < ApplicationRecord
  belongs_to :chatbot
  has_many :conversations, dependent: :nullify

  enum :provider, { telegram: 0, vk: 1, maxim: 2 }
  enum :status, { inactive: 0, active: 1, error: 2 }

  validates :provider, presence: true, uniqueness: { scope: :chatbot_id }
end
