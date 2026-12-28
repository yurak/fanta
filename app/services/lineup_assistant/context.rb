module LineupAssistant
  class Context < ApplicationService
    # Named in the answer when the manager asks where a number comes from.
    COMMON_SOURCES = {
      absences: 'FotMob match pages',
      opponent_table_position: 'FotMob league tables',
      squad_formations_and_malus: 'MantraFootball'
    }.freeze

    def initialize(team, tour)
      @team = team
      @tour = tour
    end

    def call
      {
        tour: { number: tour.number, deadline: tournament_round.deadline&.iso8601 },
        formations: formations,
        players: Squad.call(team, tournament_round),
        current_lineup: current_lineup,
        availability_checked_at: team.absences_checked_at(tour)&.iso8601,
        data_sources: data_sources,
        previous_questions: previous_questions
      }
    end

    private

    attr_reader :team, :tour

    delegate :tournament_round, to: :tour

    def formations
      TeamModule.includes(:slots).order(:id).map do |team_module|
        { name: team_module.name, slots: team_module.slots.map { |slot| slot_data(slot) } }
      end
    end

    def slot_data(slot)
      { number: slot.number, positions: slot.positions, allowed_positions: maluses(slot) }
    end

    def maluses(slot)
      slot.positions_with_malus.index_with { |position| Scores::PositionMalus::Counter.call(slot.position, [position]).to_f }
    end

    def current_lineup
      lineup = team.lineups.find_by(tour_id: tour.id)
      return unless lineup

      {
        formation: lineup.team_module.name,
        starting_player_ids: lineup.match_players.main.joins(:round_player).pluck('round_players.player_id').uniq
      }
    end

    def data_sources
      ratings = tournament_round.tournament.sofascore? ? 'SofaScore' : 'FotMob'

      COMMON_SOURCES.merge(minutes_and_scores: "#{ratings} match ratings, with MantraFootball bonuses and penalties in the scores")
    end

    # The reply does not repeat the eleven, so a follow-up about a position needs the lineup itself.
    def previous_questions
      team.assistant_questions.answered.where(tour: tour).recent.reverse.map do |previous|
        {
          question: previous.question,
          reply: previous.reply,
          risks: previous.risks,
          formation: previous.formation.presence,
          lineup: previous.lineup.map { |item| item.slice('slot', 'position', 'player_id', 'malus') }
        }
      end
    end
  end
end
