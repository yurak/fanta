module JoinCharges
  # Price of one application, in kopecks. Discounts do not add up: the first that fits is used.
  #
  # History comes from results and not from teams.league: a team is reused across seasons and its
  # league is overwritten each time.
  class Quote < ApplicationService
    NEWCOMER_PERCENT = 50
    NEW_TOURNAMENT_PERCENT = 20

    Result = Data.define(:base_amount, :amount, :discount_kind, :discount_percent)

    attr_reader :join

    def initialize(join)
      @join = join
    end

    def call
      kind, percent = discount
      base = join.tournament.subscription_price * JoinCharge::KOPECKS

      Result.new(base_amount: base, amount: base * (100 - percent) / 100, discount_kind: kind, discount_percent: percent)
    end

    private

    def discount
      return [:newcomer, NEWCOMER_PERCENT] unless finished_a_season?
      return [:new_tournament, NEW_TOURNAMENT_PERCENT] unless played_here_last_season?

      [:none, 0]
    end

    def finished_a_season?
      played.exists?(leagues: { status: :archived })
    end

    def played_here_last_season?
      played.exists?(leagues: { tournament_id: join.tournament_id, season_id: previous_season&.id })
    end

    def played
      ::Result.mantra.joins(:team).where(teams: { user_id: join.user_id }, leagues: { demo: false })
    end

    def previous_season
      Season.where(start_year: ...join.season.start_year).order(:start_year).last
    end
  end
end
