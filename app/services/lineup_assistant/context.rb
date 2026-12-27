module LineupAssistant
  class Context < ApplicationService
    PREVIOUS_QUESTIONS = 3

    def initialize(team, tour)
      @team = team
      @tour = tour
    end

    def call
      {
        tour: { number: tour.number, deadline: tournament_round.deadline&.iso8601 },
        fantasy_opponent: fantasy_opponent,
        formations: formations,
        players: Squad.call(team, tournament_round),
        current_lineup: current_lineup,
        availability_checked_at: tournament_round.schedule_refreshed_at&.iso8601,
        previous_questions: previous_questions
      }
    end

    private

    attr_reader :team, :tour

    delegate :tournament_round, to: :tour

    def fantasy_opponent
      match = Match.by_team_and_tour(team.id, tour.id).first
      return unless match

      team.opponent_by_match(match).human_name
    end

    def formations
      TeamModule.includes(:slots).order(:id).map do |team_module|
        { name: team_module.name, slots: team_module.slots.map { |slot| slot_data(slot) } }
      end
    end

    def slot_data(slot)
      { number: slot.number, positions: slot.positions, allowed_positions: slot.positions_with_malus }
    end

    def current_lineup
      lineup = team.lineups.find_by(tour_id: tour.id)
      return unless lineup

      {
        formation: lineup.team_module.name,
        starting_player_ids: lineup.match_players.main.joins(:round_player).pluck('round_players.player_id')
      }
    end

    def previous_questions
      team.assistant_questions.answered.where(tour: tour).recent.limit(PREVIOUS_QUESTIONS).reverse.map do |previous|
        { question: previous.question, reply: previous.reply }
      end
    end
  end
end
