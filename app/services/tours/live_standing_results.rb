module Tours
  class LiveStandingResults < ApplicationService
    OUTCOMES = { 1 => 'win', 0 => 'draw', -1 => 'loss' }.freeze

    def initialize(tournament_id, season_id)
      @tournament_id = tournament_id
      @season_id = season_id
    end

    def call
      live_matches.each_with_object({}) do |match, acc|
        host = match.host_score.to_i
        guest = match.guest_score.to_i
        acc[match.host_club_id] = OUTCOMES[host <=> guest]
        acc[match.guest_club_id] = OUTCOMES[guest <=> host]
      end
    end

    private

    attr_reader :tournament_id, :season_id

    def live_matches
      TournamentMatch.live
                     .joins(:tournament_round)
                     .where(tournament_rounds: { tournament_id: tournament_id, season_id: season_id })
    end
  end
end
