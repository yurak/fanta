module Manage
  class JoinChargesController < Manage::BaseController
    RETURN_PARAMS = %i[tab tournament_id page user_id team_name payment].freeze

    def update
      result = JoinCharges::AdminUpdater.call(join, hryvnias: params[:amount], mark_paid: params[:mark_paid].present?)

      redirect_back_to_list(result == :ok ? :notice : :alert, "manage.joins.charge.#{result}")
    end

    # Money taken by hand is returned by hand too: the bank knows nothing about it.
    def refund
      charge = join.charge
      charge&.with_lock do
        next unless charge.paid_manually? && charge.refund_due?

        charge.update!(paid_manually: false, status: charge.payments.any?(&:success?) ? :paid : :refunded)
      end

      redirect_back_to_list(:notice, 'manage.joins.charge.ok')
    end

    private

    def redirect_back_to_list(kind, key)
      redirect_to manage_joins_path(params.permit(*RETURN_PARAMS).compact_blank), kind => t(key)
    end

    def join
      @join ||= Join.find(params.expect(:join_id))
    end
  end
end
