module PlayerAbsences
  class Syncer < ApplicationService
    SIDES = %w[homeTeam awayTeam].freeze

    def initialize(match, lineup)
      @match = match
      @lineup = lineup
    end

    def call
      return false unless data?

      PlayerAbsence.transaction do
        store_listed
        remove_recovered
      end

      true
    end

    private

    attr_reader :match, :lineup

    def data?
      SIDES.all? { |side| lineup&.dig(side).present? }
    end

    def store_listed
      listed_players.each do |player|
        PlayerAbsence.find_or_initialize_by(player_id: player.id)
                     .update!(**attributes_for(player), updated_at: Time.current)
      end
    end

    def remove_recovered
      PlayerAbsence.joins(:player)
                   .where(players: { club_id: [match.host_club_id, match.guest_club_id] })
                   .where.not(player_id: listed_players.map(&:id))
                   .delete_all
    end

    def listed_players
      @listed_players ||= Player.where(fotmob_id: unavailabilities.keys).to_a
    end

    def attributes_for(player)
      unavailability = unavailabilities.fetch(player.fotmob_id)
      type = unavailability['type']

      {
        kind: PlayerAbsence.kinds.key?(type) ? type : 'other',
        expected_return: unavailability['expectedReturn'].to_s
      }
    end

    def unavailabilities
      @unavailabilities ||= SIDES.flat_map { |side| Array(lineup[side]['unavailable']) }
                                 .to_h { |entry| [entry['id'].to_i, entry['unavailability'] || {}] }
    end
  end
end
