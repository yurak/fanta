class AssistantQuestion < ApplicationRecord
  DAILY_LIMIT = 20
  HISTORY_SIZE = 5
  PENDING_TIMEOUT = 5.minutes

  belongs_to :team
  belongs_to :user
  belongs_to :tour

  has_many :assistant_calls, dependent: :destroy

  enum :status, { pending: 0, answered: 1, failed: 2 }

  normalizes :question, with: ->(question) { question.strip }

  validates :question, length: { in: 3..500 }

  scope :recent, -> { order(created_at: :desc, id: :desc).limit(HISTORY_SIZE) }
  scope :in_progress, -> { pending.where(created_at: PENDING_TIMEOUT.ago..) }
  scope :last_day, -> { where(created_at: 1.day.ago..) }
  # The calls hold the whole prompts, so a list reads only their totals.
  scope :with_call_totals, lambda {
    left_joins(:assistant_calls).group(:id).select(
      'assistant_questions.*',
      'SUM(assistant_calls.cost) AS calls_cost',
      'SUM(assistant_calls.input_tokens) AS calls_input_tokens',
      'SUM(assistant_calls.output_tokens) AS calls_output_tokens',
      'SUM(assistant_calls.duration_ms) AS calls_duration_ms'
    )
  }

  def stale?
    pending? && created_at < PENDING_TIMEOUT.ago
  end
end
