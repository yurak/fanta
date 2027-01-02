class DashboardRowSerializer < ActiveModel::Serializer
  include Rails.application.routes.url_helpers

  attributes :id, :league, :team, :tours, :auction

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

  def tours
    object.tours.map { |entry| tour_entry(entry) }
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

  def tour_entry(entry)
    {
      id: entry.tour.id, number: entry.tour.number, state: entry.state,
      deadline: entry.deadline, lineup_set: entry.lineup_set, path: tour_path(entry.tour),
      match: match_of(entry)
    }
  end

  def match_of(entry)
    return nil unless entry.my_lineup || entry.match

    {
      id: entry.match&.id,
      opponent: opponent_of(entry.opponent),
      my_score: score_of(entry.my_lineup), my_goals: goals_of(entry.my_lineup),
      my_played: entry.my_played,
      opponent_score: score_of(entry.opponent_lineup), opponent_goals: goals_of(entry.opponent_lineup),
      opponent_played: entry.opponent_played,
      position: entry.my_lineup&.position,
      path: entry.match ? match_path(entry.match) : nil
    }
  end

  def opponent_of(team)
    return nil unless team

    {
      id: team.id, name: team.human_name.presence || team.name,
      code: team.code.presence || team.name, logo: team.logo_path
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
