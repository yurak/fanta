module JoinCharges
  # An admin sets the amount of an unpaid application and, optionally, records that the money came
  # some other way. Zero makes it free. Returns :ok or the reason of a refusal.
  class AdminUpdater < ApplicationService
    MAX_HRYVNIAS = 100_000

    attr_reader :join, :hryvnias, :mark_paid

    def initialize(join, hryvnias:, mark_paid: false)
      @join = join
      @hryvnias = BigDecimal(hryvnias.to_s.tr(',', '.'), exception: false)
      @mark_paid = mark_paid
    end

    def call
      return :invalid_amount unless hryvnias&.finite? && hryvnias.between?(0, MAX_HRYVNIAS)

      join.with_lock do
        charge = join.charge || join.create_charge!(base_amount: base_amount, amount: base_amount)
        charge.with_lock { update(charge) }
      end
    end

    private

    def update(charge)
      return :already_paid if charge.paid?

      withdrawn = JoinPayments::InvoiceCanceller.call(charge)
      # The bank may have just told that the old invoice was paid.
      return :already_paid if charge.reload.paid?
      return :bank_busy unless withdrawn

      charge.update!(**new_amount(charge), **settlement)
      :ok
    end

    def new_amount(charge)
      return {} if charge.amount == amount

      { amount: amount, discount_kind: :manual, discount_percent: 0 }
    end

    def settlement
      return { status: :unpaid } unless mark_paid || amount.zero?

      { status: :paid, paid_at: Time.current, paid_manually: amount.positive? }
    end

    def amount
      @amount ||= (hryvnias * JoinCharge::KOPECKS).round
    end

    def base_amount
      join.tournament.subscription_price ? join.tournament.subscription_price * JoinCharge::KOPECKS : amount
    end
  end
end
