module Matches
  class Detail < ApplicationService
    Row = Struct.new(:match, :tour, :host, :guest, :round_matches, keyword_init: true)
    Side = Struct.new(:team, :score, :goals, :players_with_score, :module_name, :defence_bonus,
                      :starters, :subs, :not_in_squad, keyword_init: true)
    Slotted = Struct.new(:match_player, :slot, :fixture, keyword_init: true)
    Fixture = Struct.new(:opponent, :home, keyword_init: true)
    Strip = Struct.new(:match, :host, :guest, :current, keyword_init: true)
    StripSide = Struct.new(:team, :score, :goals, keyword_init: true)

    def initialize(match)
      @match = match
    end

    def call
      Row.new(
        match: match, tour: tour,
        host: side(match.host), guest: side(match.guest),
        round_matches: round_matches
      )
    end

    private

    attr_reader :match

    def tour
      @tour ||= match.tour
    end

    def deadlined?
      return @deadlined if defined?(@deadlined)

      @deadlined = tour.deadlined?
    end

    def side(team)
      lineup = shown_lineup(team)
      return Side.new(team: team, starters: [], subs: [], not_in_squad: []) if lineup.nil?

      Side.new(
        team: team,
        score: lineup.total_score.to_f,
        goals: lineup.goals.to_i,
        players_with_score: lineup.mp_with_score,
        module_name: lineup.team_module&.name,
        defence_bonus: lineup.defence_bonus,
        starters: starters(lineup),
        subs: subs(lineup),
        not_in_squad: not_in_squad(lineup)
      )
    end

    def shown_lineup(team)
      return unless deadlined?

      lineups[team.id]
    end

    def starters(lineup)
      slots = lineup.team_module.slots.to_a

      fielded = lineup.match_players.for_form.select { |mp| mp.real_position.present? }

      fielded.each_with_index.map { |mp, index| slotted(mp, slots[index]) }
    end

    def subs(lineup)
      lineup.match_players.subs_bench.map { |mp| slotted(mp) }
    end

    def not_in_squad(lineup)
      lineup.match_players.not_in_lineup.order(:id).map { |mp| slotted(mp) }
    end

    def slotted(match_player, slot = nil)
      Slotted.new(match_player: match_player, slot: slot, fixture: fixtures[match_player.club&.id])
    end

    def fixtures
      @fixtures ||= tour.tournament_round.tournament_matches.includes(:host_club, :guest_club)
                        .each_with_object({}) do |real_match, acc|
        acc[real_match.host_club_id] = Fixture.new(opponent: real_match.guest_club, home: true)
        acc[real_match.guest_club_id] = Fixture.new(opponent: real_match.host_club, home: false)
      end
    end

    def lineups
      @lineups ||= Lineup.where(tour_id: match.tour_id)
                         .includes(team_module: :slots)
                         .index_by(&:team_id)
    end

    def round_matches
      tour.matches.includes(:host, :guest).sort_by(&:id).map do |round_match|
        Strip.new(
          match: round_match, current: round_match.id == match.id,
          host: strip_side(round_match.host), guest: strip_side(round_match.guest)
        )
      end
    end

    def strip_side(team)
      lineup = shown_lineup(team)
      return StripSide.new(team: team) if lineup.nil?

      StripSide.new(team: team, score: lineup.total_score.to_f, goals: lineup.goals.to_i)
    end
  end
end
