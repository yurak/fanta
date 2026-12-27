module LineupAssistant
  class Context
    class Squad < ApplicationService
      LAST_ROUNDS = 5

      def initialize(team, tournament_round)
        @team = team
        @tournament_round = tournament_round
      end

      def call
        players.map { |player| player_data(player) }
      end

      private

      attr_reader :team, :tournament_round

      def players
        @players ||= team.players.includes(:positions, :club, :player_absences).order(:id).to_a.uniq
      end

      def player_data(player)
        history = history_by_player.fetch(player.id, [])

        {
          id: player.id,
          name: player.full_name,
          positions: player.position_names,
          club: player.club.name,
          match: match_data(player.club_id),
          absence: absence_data(player.current_absence(tournament_round.tournament_id)),
          season: season_data(history),
          last_rounds: last_rounds(history)
        }
      end

      def match_data(club_id)
        match = matches.find { |m| [m.host_club_id, m.guest_club_id].include?(club_id) }
        return unless match

        home = match.host_club_id == club_id
        opponent = home ? match.guest_club : match.host_club

        {
          opponent: opponent.name,
          venue: home ? 'home' : 'away',
          kickoff_utc: match.utc_datetime&.iso8601,
          opponent_table_position: table_positions[opponent.id]
        }
      end

      def matches
        @matches ||= tournament_round.tournament_matches.includes(:host_club, :guest_club).to_a
      end

      def table_positions
        @table_positions ||= Standing.where(tournament_id: tournament_round.tournament_id)
                                     .by_season(tournament_round.season_id)
                                     .pluck(:club_id, :position).to_h
      end

      def absence_data(absence)
        return unless absence

        { kind: absence.kind, expected_return: absence.expected_return }
      end

      def season_data(history)
        scores = history.select { |round_player| round_player.score&.positive? }.map(&:result_score)
        average = (scores.sum.to_f / scores.size).round(2) if scores.any?

        { appearances: scores.size, average_score: average }
      end

      def last_rounds(history)
        history.last(LAST_ROUNDS).map do |round_player|
          {
            round: round_player.tournament_round.number,
            minutes: round_player.played_minutes,
            score: round_player.result_score.to_f,
            in_squad: round_player.in_squad
          }
        end
      end

      def history_by_player
        @history_by_player ||= RoundPlayer.where(tournament_round: earlier_rounds, player_id: players.map(&:id))
                                          .includes(:tournament_round, player: :positions)
                                          .sort_by { |round_player| round_player.tournament_round.number }
                                          .group_by(&:player_id)
      end

      def earlier_rounds
        TournamentRound.by_tournament(tournament_round.tournament_id)
                       .by_season(tournament_round.season_id)
                       .where(number: ...tournament_round.number, deadline: ...Time.current)
      end
    end
  end
end
