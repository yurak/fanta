module Tours
  class MatchRows < ApplicationService
    Side = Struct.new(:team, :lineup_set, :score, :goals, :played, keyword_init: true)
    Row = Struct.new(:match, :host, :guest, keyword_init: true)

    def initialize(tour)
      @tour = tour
    end

    def call
      matches.map do |match|
        Row.new(
          match: match,
          host: side(match.host, lineups[match.host_id]),
          guest: side(match.guest, lineups[match.guest_id])
        )
      end
    end

    private

    attr_reader :tour

    def side(team, lineup)
      Side.new(
        team: team,
        lineup_set: !lineup.nil?,
        score: scored? ? lineup&.total_score&.to_f : nil,
        goals: scored? ? lineup&.goals : nil,
        played: played_count(lineup)
      )
    end

    def played_count(lineup)
      return nil unless scored? && lineup

      played_counts.fetch(lineup.id, 0)
    end

    def played_counts
      @played_counts ||= load_played_counts
    end

    def load_played_counts
      lineup_ids = lineups.values.map(&:id)
      return {} if lineup_ids.empty?

      MatchPlayer.main_with_score.reorder(nil).where(lineup_id: lineup_ids).group(:lineup_id).count
    end

    def scored?
      tour.deadlined?
    end

    def matches
      @matches ||= tour.matches.includes(:host, :guest).order(:id).to_a
    end

    def lineups
      @lineups ||= Lineup.where(tour: tour, team_id: team_ids).index_by(&:team_id)
    end

    def team_ids
      matches.flat_map { |match| [match.host_id, match.guest_id] }.uniq
    end
  end
end
