module Lineups
  class Saver < ApplicationService
    Result = Struct.new(:lineup, :errors)

    CHANGED = 'The lineup or its players changed since the check. Run check_lineup again.'.freeze

    def initialize(user, attributes, code)
      @user = user
      @attributes = attributes
      @code = code
    end

    def call
      Lineup.uncached { Lineup.transaction { save_under_lock } }
    end

    private

    attr_reader :user, :attributes, :code

    def save_under_lock
      Tour.lock.find_by(id: attributes[:tour_id])
      refusals.any? ? Result.new(nil, refusals) : Result.new(save_lineup, [])
    end

    def draft
      @draft ||= Draft.new(user, **attributes)
    end

    def refusals
      @refusals ||= draft.errors.presence || code_errors
    end

    def code_errors
      draft.code == code.to_s ? [] : [CHANGED]
    end

    def save_lineup
      lineup = draft.current_lineup ? replace_lineup(draft.current_lineup) : create_lineup
      create_match_players(lineup)
      lineup
    end

    def create_lineup
      Lineup.create!(team: draft.team, tour: draft.tour, team_module: draft.team_module, creation_type: :manual)
    end

    def replace_lineup(lineup)
      lineup.update!(team_module: draft.team_module, creation_type: :manual, last_edited_at: Time.current,
                     substitutes: nil)
      lineup.match_players.destroy_all
      lineup
    end

    def create_match_players(lineup)
      draft.main_slots.each { |placement| create_match_player(lineup, placement.player, placement.slot.position) }
      draft.bench_players.each { |player| create_match_player(lineup, player, nil) }
    end

    def create_match_player(lineup, player, real_position)
      lineup.match_players.create!(real_position: real_position,
                                   round_player: RoundPlayer.for_round(draft.tour.tournament_round, player))
    end
  end
end
