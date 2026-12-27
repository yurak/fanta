module JoinCharges
  class History < ApplicationService
    attr_reader :user

    def initialize(user)
      @user = user
    end

    def call
      settled.or(received)
             .where(join_id: user.joins.select(:id))
             .preload(:payments, join: %i[tournament season])
             .order(JoinCharge.arel_table[:paid_at].desc.nulls_last, id: :desc)
             .load
    end

    private

    def settled
      JoinCharge.where(status: %i[paid refunded]).where.not(amount: 0)
    end

    def received
      JoinCharge.where(paid_manually: true).or(JoinCharge.where(id: JoinPayment.success.select(:join_charge_id)))
    end
  end
end
