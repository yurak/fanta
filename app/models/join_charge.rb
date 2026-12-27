# What a manager owes for one application. Amounts are in kopecks. Each attempt to pay it through the
# bank is a JoinPayment.
class JoinCharge < ApplicationRecord
  KOPECKS = 100
  STATES = %w[refund_due free checking unpaid paid refunded].freeze

  belongs_to :join, inverse_of: :charge
  has_many :payments, class_name: 'JoinPayment', dependent: :destroy, inverse_of: :join_charge

  audited only: %i[amount status paid_manually]

  enum :status, { unpaid: 0, paid: 1, refunded: 2 }
  enum :discount_kind, { none: 0, newcomer: 1, new_tournament: 2, manual: 3 }, prefix: :discount

  validates :join_id, uniqueness: true
  validates :base_amount, :amount, numericality: { only_integer: true, greater_than_or_equal_to: 0 }

  # SQL twin of #refund_due?: more money received than the join is entitled to keep.
  scope :refund_due, lambda {
    joins(:join).where(<<~SQL.squish, success: JoinPayment.statuses[:success], rejected: Join.statuses[:rejected])
      (SELECT COUNT(*) FROM join_payments
        WHERE join_payments.join_charge_id = join_charges.id AND join_payments.status = :success)
      + CASE WHEN join_charges.paid_manually THEN 1 ELSE 0 END
      > CASE WHEN joins.status = :rejected THEN 0 ELSE 1 END
    SQL
  }

  scope :owed, lambda {
    where.not(status: :paid).where.not(amount: 0).joins(:join).merge(Join.where.not(status: :rejected))
  }
  scope :being_checked, lambda {
    where.not(status: :paid).where(id: JoinPayment.where(status: %i[processing hold]).select(:join_charge_id))
  }

  # SQL twin of JoinPaymentsHelper#charge_state, with the same precedence.
  def self.in_state(state)
    return refund_due if state.to_s == 'refund_due'

    settled = where.not(id: unscoped.refund_due.select(:id))
    return settled.where(amount: 0) if state.to_s == 'free'

    settled = settled.where.not(amount: 0)
    return settled.being_checked if state.to_s == 'checking'

    settled.where.not(id: unscoped.being_checked.select(:id)).where(status: state)
  end

  def free?
    amount.zero?
  end

  def received_count
    payments.count(&:success?) + (paid_manually? ? 1 : 0)
  end

  def received_amount
    payments.select(&:success?).sum(&:amount) + (paid_manually? ? amount : 0)
  end

  def overpaid?
    received_count > 1
  end

  def refund_due?
    received_count > (join.rejected? ? 0 : 1)
  end

  def last_payment
    payments.max_by(&:id)
  end

  # Money that was returned is owed again, unless the application was rejected.
  def payable?
    !paid? && !free? && !join.rejected?
  end

  def checking?
    !paid? && payments.any? { |payment| payment.processing? || payment.hold? }
  end
end
