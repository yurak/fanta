class DashboardRowSerializer < ActiveModel::Serializer
  include Rails.application.routes.url_helpers

  attributes :id, :league, :team, :tour, :match, :auction

  def id
    object.league.id
  end

  def league
    {
      id: object.league.id,
      name: object.league.division_with_name,
      mode: object.league.fanta? ? 'fanta' : 'mantra',
      logo: ActionController::Base.helpers.asset_path(object.league.tournament.logo_path),
      path: league_results_path(object.league)
    }
  end

  def team
    {
      id: object.team.id,
      name: object.team.human_name.presence || object.team.name,
      code: object.team.code.presence || object.team.name,
      logo: object.team.logo_path
    }
  end

  def tour
    return nil unless object.tour

    {
      id: object.tour.id, number: object.tour.number, state: object.tour_state,
      deadline: object.tour_deadline, lineup_set: object.lineup_set, path: tour_path(object.tour)
    }
  end

  def match
    return nil unless object.my_lineup || object.match

    {
      opponent: opponent,
      my_score: score_of(object.my_lineup), my_goals: goals_of(object.my_lineup),
      opponent_score: score_of(object.opponent_lineup), opponent_goals: goals_of(object.opponent_lineup),
      position: object.my_lineup&.position,
      path: object.match ? match_path(object.match) : nil
    }
  end

  def auction
    return nil unless object.auction

    {
      id: object.auction.id, number: object.auction.number, state: object.auction_state,
      deadline: object.auction_deadline, month: object.auction_month,
      round_number: object.auction_round&.number, path: auction_path
    }
  end

  private

  def opponent
    return nil unless object.opponent

    {
      name: object.opponent.human_name.presence || object.opponent.name,
      code: object.opponent.code.presence || object.opponent.name,
      logo: object.opponent.logo_path
    }
  end

  def score_of(lineup)
    lineup&.final_score&.to_f
  end

  def goals_of(lineup)
    lineup&.final_goals
  end

  def auction_path
    case object.auction_state
    when :sales then sales_league_auction_path(object.league, object.auction)
    when :bids then object.auction_round ? auction_round_path(object.auction_round) : league_auction_path(object.league, object.auction)
    else league_auction_path(object.league, object.auction)
    end
  end
end
