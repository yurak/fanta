module Lineups
  class Upcoming < ApplicationService
    Entry = Struct.new(:league, :tour, :team, :lineup, keyword_init: true)

    def initialize(user)
      @user = user
    end

    def call
      teams.flat_map { |team| team_entries(team) }.sort_by { |entry| sort_key(entry) }
    end

    private

    attr_reader :user

    def teams
      @teams ||= user.teams.joins(:league).merge(League.active).includes(league: :division).to_a
    end

    def team_entries(team)
      tours.fetch(team.league_id, []).map do |tour|
        Entry.new(league: team.league, tour: tour, team: team, lineup: lineups[[tour.id, team.id]])
      end
    end

    def tours
      @tours ||= Tour.set_lineup.where(league_id: teams.map(&:league_id)).includes(:tournament_round).group_by(&:league_id)
    end

    def lineups
      @lineups ||= Lineup.where(team_id: teams.map(&:id), tour_id: tours.values.flatten.map(&:id))
                         .includes(:team_module, match_players: { round_player: [:club, { player: :club }] })
                         .index_by { |lineup| [lineup.tour_id, lineup.team_id] }
    end

    def sort_key(entry)
      [entry.tour.tournament_round.deadline&.to_i || Float::INFINITY, entry.league.id, entry.tour.id]
    end
  end
end
