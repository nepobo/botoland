class KnowledgeBase < ApplicationRecord
  belongs_to :workspace

  has_many :chatbot_documents, dependent: :destroy
  has_many :ai_agents, dependent: :nullify

  validates :name, :slug, presence: true
  validates :slug, uniqueness: { scope: :workspace_id }
  validate :slug_format

  before_validation :assign_slug, on: :create

  def to_s
    name
  end

  private

  def assign_slug
    return if slug.present?

    base_slug = name.to_s.parameterize.presence || "knowledge-base"
    candidate = base_slug
    suffix = 2
    relation = workspace ? workspace.knowledge_bases.where.not(id: id) : KnowledgeBase.none

    while relation.exists?(slug: candidate)
      candidate = "#{base_slug}-#{suffix}"
      suffix += 1
    end

    self.slug = candidate
  end

  def slug_format
    return if slug.blank? || slug.match?(/\A[a-z0-9-]+\z/)

    errors.add(:slug, "is invalid")
  end
end
