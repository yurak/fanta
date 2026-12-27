class AssistantQuestion < ApplicationRecord
  DAILY_LIMIT = 20
  HISTORY_SIZE = 5
  PENDING_TIMEOUT = 5.minutes

  belongs_to :team
  belongs_to :user
  belongs_to :tour

  enum :status, { pending: 0, answered: 1, failed: 2 }

  normalizes :question, with: ->(question) { question.strip }

  validates :question, length: { in: 3..500 }

  scope :recent, -> { order(created_at: :desc, id: :desc).limit(HISTORY_SIZE) }
  scope :in_progress, -> { pending.where(created_at: PENDING_TIMEOUT.ago..) }
  scope :last_day, -> { where(created_at: 1.day.ago..) }

  def stale?
    pending? && created_at < PENDING_TIMEOUT.ago
  end
end
