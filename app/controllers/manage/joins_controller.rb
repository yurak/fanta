module Manage
  class JoinsController < Manage::BaseController
    PAYMENT_FILTERS = %w[paid unpaid].freeze
    TABS = %w[pending initial approved rejected].freeze

    def index
      @tab = TABS.include?(params[:tab]) ? params[:tab] : TABS.first
      @tournament_id = params[:tournament_id].presence&.to_i
      @tournament_counts = tournament_counts
      @joins = joins_for_tab
      @refunds_due = JoinCharge.refund_due.includes(:payments, join: %i[tournament user team]).order(:id)
    end

    def approve
      league = League.find(params.expect(:league_id))

      join.update!(status: :approved)
      join.team.update!(league: league)

      bid = join.auction_bid
      if bid.auction_round_id.nil?
        auction_round = league.auctions.active.first&.auction_rounds&.last
        bid.update!(auction_round: auction_round) if auction_round
      end

      redirect_to manage_joins_path(return_params), notice: t('manage.joins.approved')
    end

    def reject
      join.update!(status: :rejected)
      withdraw_invoice
      redirect_to manage_joins_path(return_params), notice: t('manage.joins.rejected')
    end

    private

    # Waits for an invoice that is being opened at this very moment, so it is withdrawn as well.
    def withdraw_invoice
      join.charge&.with_lock { JoinPayments::InvoiceCanceller.call(join.charge) }
    end

    def return_params
      { tab: 'pending', tournament_id: params[:tournament_id].presence, page: params[:page].presence,
        user_id: params[:user_id].presence, team_name: params[:team_name].presence,
        payment: params[:payment].presence }.compact
    end

    def joins_for_tab
      scope = apply_search(base_scope_for_tab)
      scope = scope.where(tournament_id: @tournament_id) if @tournament_id
      scope.page(params[:page]).per(PER_PAGE)
    end

    def base_scope_for_tab
      scope = Join.current_season.public_send(@tab)
                  .includes(:tournament, charge: :payments, team: { league: :season }, user: :user_profile)
      case @tab
      when 'pending'
        scope.order('tournaments.id, joins.created_at ASC').references(:tournaments)
      when 'initial', 'rejected'
        scope.order(created_at: :asc)
      when 'approved'
        scope.order('tournaments.name, leagues.name').references(:tournaments, :leagues)
      end
    end

    def tournament_counts
      counts = apply_search(Join.current_season.public_send(@tab)).group(:tournament_id).count
      Tournament.where(id: counts.keys).order(:id).index_with { |t| counts[t.id] }
    end

    def apply_search(scope)
      scope = scope.where(user_id: params[:user_id]) if params[:user_id].present?
      scope = filter_by_payment(scope)
      return scope if params[:team_name].blank?

      scope.where(team: Team.where('human_name ILIKE ?', "%#{params[:team_name]}%"))
    end

    def filter_by_payment(scope)
      return scope if PAYMENT_FILTERS.exclude?(params[:payment])

      paid = JoinCharge.paid.select(:join_id)
      params[:payment] == 'paid' ? scope.where(id: paid) : scope.where.not(id: paid)
    end

    def join
      @join ||= Join.find(params.expect(:id))
    end
  end
end
