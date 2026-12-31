module Lineups
  class Draft
    class SquadCheck < ApplicationService
      def initialize(team, tour, ids, players_by_id)
        @team = team
        @tour = tour
        @ids = ids
        @players_by_id = players_by_id
      end

      def call
        Validator.call(team, tour, ids, ids.size).map { |error| message(error) }
      end

      private

      attr_reader :team, :tour, :ids, :players_by_id

      def message(error)
        case error
        when :incomplete then "Unknown player ids: #{(ids.uniq - players_by_id.keys).join(', ')}."
        when :duplicates then "Used more than once: #{labels(repeated_ids)}."
        when :outside_pool then "Not in this team's squad: #{labels(ids.uniq - squad_ids)}."
        when :national_limits then 'The national team limits of this tour are not met.'
        end
      end

      def repeated_ids
        ids.tally.select { |_, count| count > 1 }.keys
      end

      def squad_ids
        @squad_ids ||= team.player_ids
      end

      def labels(listed)
        listed.map { |id| squad_ids.include?(id) ? "#{players_by_id[id].full_name} (#{id})" : id }.join(', ')
      end
    end
  end
end
