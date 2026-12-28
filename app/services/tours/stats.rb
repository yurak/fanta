module Tours
  class Stats < ApplicationService
    TOP_PICKS = 5

    StandingRow = Struct.new(:standing, :live_result, keyword_init: true)
    Result = Struct.new(:tournament_round, :best_picks, :fixtures, :standings, keyword_init: true)

    def initialize(tour)
      @tour = tour
    end

    def call
      Result.new(tournament_round: tournament_round, best_picks: best_picks,
                 fixtures: fixtures, standings: standings)
    end

    private

    attr_reader :tour

    def best_picks
      return [] unless tour.mantra? && tour.deadlined?

      MatchPlayer.by_tour(tour.id).main_with_score
                 .includes(round_player: [:club, { player: %i[club national_team] }], lineup: :team)
                 .sort_by { |match_player| -match_player.total_score }
                 .take(TOP_PICKS)
    end

    def fixtures
      return [] unless tour.mantra?

      Fixtures.call(tour)
    end

    def standings
      rows = Standing.where(tournament_id: tournament_round.tournament_id)
                     .by_season(tournament_round.season_id).ordered.includes(:club).to_a
      return [] if rows.empty?

      live = LiveStandingResults.call(tournament_round.tournament_id, tournament_round.season_id)
      rows.map { |standing| StandingRow.new(standing: standing, live_result: live[standing.club_id]) }
    end

    def tournament_round
      @tournament_round ||= tour.tournament_round
    end
  end
end
