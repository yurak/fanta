module JoinCharges
  # Fixes the amount owed at the moment of applying. An existing charge is left alone, unless its
  # money was returned: applying again then costs money again.
  class Creator < ApplicationService
    attr_reader :join

    def initialize(join)
      @join = join
    end

    def call
      return unless chargeable?

      charge = join.charge || join.build_charge
      return charge if charge.persisted? && !charge.refunded?

      charge.update!(**Quote.call(join).to_h, status: :unpaid, paid_manually: false, paid_at: nil)
      charge
    end

    private

    def chargeable?
      Monobank.enabled? && join.tournament.mantra? && join.tournament.subscription_price.present?
    end
  end
end
