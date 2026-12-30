module JoinCharges
  class Query
    PRELOADS = [:payments, { join: %i[tournament user] }].freeze
    NEWEST_FIRST = Arel.sql('COALESCE(join_charges.paid_at, join_charges.created_at) DESC, join_charges.id DESC')

    attr_reader :state, :user_id, :email, :search

    def initialize(params)
      @season_id = params[:season_id]
      @tournament_id = params[:tournament_id]
      @state = JoinCharge::STATES.find { |state| state == params[:state] }
      @user_id = params[:user_id].to_s.strip[/\A\d+\z/]
      @email = clean_text(params[:email])
      @search = clean_text(params[:search])
    end

    def charges
      found = search ? in_scope.and(matching_search) : in_scope
      found = found.in_state(state) if state
      found = found.and(charges_of(User.where(id: user_id))) if user_id
      found = found.and(charges_of(users_like(:email, email))) if email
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
      !latest_season? || [tournament, state, user_id, email, search].any?
    end

    private

    def clean_text(value)
      value.delete("\0").strip.presence if value.is_a?(String)
    end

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
      charges_of(users_like(:name, search))
        .or(JoinCharge.where(id: JoinPayment.where(invoice_id: search).select(:join_charge_id)))
    end

    def users_like(column, text)
      User.where(User.arel_table[column].matches("%#{User.sanitize_sql_like(text)}%"))
    end

    def charges_of(users)
      JoinCharge.where(join_id: Join.where(user_id: users.select(:id)).select(:id))
    end
  end
end
