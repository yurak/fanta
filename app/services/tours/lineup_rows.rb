module Tours
  class LineupRows < ApplicationService
    Row = Struct.new(:team, :lineup_id, :score, keyword_init: true)

    def initialize(tour)
      @tour = tour
    end

    def call
      return [] if tour.inactive?

      tour.deadlined? ? ranked_rows : squad_rows
    end

    private

    attr_reader :tour

    def ranked_rows
      ranked = tour.lineups.ranked.includes(:team).to_a
      scored = ranked.map do |lineup|
        Row.new(team: lineup.team, lineup_id: lineup.id, score: lineup.total_score.to_f)
      end

      scored + teams_without(ranked.map(&:team_id)).map { |team| Row.new(team: team) }
    end

    def squad_rows
      lineups = tour.lineups.index_by(&:team_id)

      league_teams.map { |team| Row.new(team: team, lineup_id: lineups[team.id]&.id) }
    end

    def teams_without(team_ids)
      league_teams.reject { |team| team_ids.include?(team.id) }
    end

    def league_teams
      @league_teams ||= tour.league.teams.to_a
    end
  end
end
