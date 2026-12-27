module JoinCharges
  class Query
    PRELOADS = [:payments, { join: %i[tournament user] }].freeze
    NEWEST_FIRST = Arel.sql('COALESCE(join_charges.paid_at, join_charges.created_at) DESC, join_charges.id DESC')

    attr_reader :state, :search

    def initialize(params)
      @season_id = params[:season_id]
      @tournament_id = params[:tournament_id]
      @state = JoinCharge::STATES.find { |state| state == params[:state] }
      @search = params[:search].is_a?(String) ? params[:search].delete("\0").strip.presence : nil
    end

    def charges
      found = search ? in_scope.and(matching_search) : in_scope
      found = found.in_state(state) if state
      found.includes(*PRELOADS).order(NEWEST_FIRST)
    end

    def received
      by_bank = JoinPayment.success.where(join_charge_id: in_scope.select(:id)).sum(:amount)
      by_bank + in_scope.where(paid_manually: true).sum(:amount)
    end

    def outstanding
      in_scope.owed.sum(:amount)
    end

    def refunds_due
      in_scope.refund_due.count
    end

    def seasons
      @seasons ||= Season.where(id: Join.where.associated(:charge).select(:season_id))
                         .or(Season.where(id: latest_season)).order(start_year: :desc).to_a
    end

    def season
      @season ||= seasons.find { |season| season.id.to_s == @season_id } || latest_season
    end

    def latest_season?
      season == latest_season
    end

    def tournaments
      @tournaments ||= Tournament.where(id: season_joins.where.associated(:charge).select(:tournament_id))
                                 .order(:name, :id).to_a
    end

    def tournament
      tournaments.find { |tournament| tournament.id.to_s == @tournament_id }
    end

    def filtered?
      !latest_season? || [tournament, state, search].any?
    end

    private

    def latest_season
      return @latest_season if defined?(@latest_season)

      @latest_season = Season.last
    end

    def season_joins
      Join.where(season_id: season)
    end

    def in_scope
      joins = tournament ? season_joins.where(tournament_id: tournament) : season_joins
      JoinCharge.where(join_id: joins.select(:id))
    end

    def matching_search
      users = User.where('name ILIKE ?', "%#{User.sanitize_sql_like(search)}%")
      JoinCharge.where(join_id: Join.where(user_id: users.select(:id)).select(:id))
                .or(JoinCharge.where(id: JoinPayment.where(invoice_id: search).select(:join_charge_id)))
    end
  end
end
