# One monobank invoice. The statuses are the bank's own.
class JoinPayment < ApplicationRecord
  belongs_to :join_charge, inverse_of: :payments
  has_many :notifications, as: :notifiable, dependent: :destroy

  enum :status, { created: 0, processing: 1, hold: 2, success: 3, failure: 4, reversed: 5, expired: 6 }

  UNSETTLED = %w[created processing hold].freeze

  scope :unsettled, -> { where(status: UNSETTLED) }

  validates :invoice_id, presence: true, uniqueness: true
  validates :page_url, :expires_at, presence: true
  validates :amount, numericality: { only_integer: true, greater_than: 0 }

  def unsettled?
    UNSETTLED.include?(status)
  end
end
