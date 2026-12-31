module Lineups
  class Validator < ApplicationService
    def initialize(team, tour, player_ids, required_count)
      @team = team
      @tour = tour
      @player_ids = player_ids
      @required_count = required_count
    end

    def call
      return [:incomplete] if players_incomplete?

      {
        duplicates: duplicate_players.any?,
        outside_pool: players_outside_pool?,
        national_limits: invalid_players_count?
      }.select { |_, broken| broken }.keys
    end

    private

    attr_reader :team, :tour, :player_ids, :required_count

    def players_incomplete?
      return true if player_ids.blank? || player_ids.size != required_count || player_ids.any?(&:blank?)

      Player.where(id: player_ids).distinct.count != player_ids.uniq.size
    end

    def players_outside_pool?
      ids = player_ids.map(&:to_i).uniq

      pool_scope.where(id: ids).distinct.count != ids.size
    end

    def pool_scope
      return team.players unless tour.fanta?

      round = tour.tournament_round
      round.national_matches.exists? ? Player.by_national_tournament_round(round) : Player.by_tournament_round(round)
    end

    def invalid_players_count?
      return false unless tour.national?

      national_team_ids = Player.find(player_ids).map(&:national_team_id)
      return true if national_team_ids.uniq.count < tour.national_teams_count

      national_teams_hash = national_team_ids.tally
      return true if national_teams_hash.values.max > tour.max_country_players

      false
    end

    def duplicate_players
      player_ids.find_all { |id| player_ids.rindex(id) != player_ids.index(id) }
    end
  end
end
