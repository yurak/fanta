module Players
  module Transfermarkt
    class PositionMapper < ApplicationService
      MIN_SEASON_NUMBER = 15
      MIN_DEF_NUMBER = 10
      MIN_POS_NUMBER = 5
      SECOND_COEFFICIENT = 0.3
      LOW_COEFFICIENT = 0.1
      MIN_FW_MATCHES = 3
      FORWARD = 'FW'.freeze
      STRIKER = 'ST'.freeze
      WING_BACK = 'WB'.freeze
      ATTACK_POS = [FORWARD, STRIKER].freeze
      DEFENCE_POS = %w[CB RB LB].freeze
      FULLBACK_POS = %w[RB LB].freeze
      LOWER_POS_PAIRS = [%w[CM DM]].freeze
      VIOLET_LINE_POS = %w[W AM].freeze
      FORBIDDEN_PAIRS = { 'CM' => %w[CB RB LB], 'DM' => %w[W AM] }.freeze

      attr_reader :player, :current_year

      def initialize(player, year, base_positions: nil)
        @player = player
        @current_year = year
        @base_positions = base_positions
      end

      def call
        return [] unless player&.tm_id

        prepare_analyzed_data
        return base_position_fallback if mantra_arr.first&.second.to_i < MIN_POS_NUMBER

        @result_arr = [first_pos]
        process_strikers
        return @result_arr if ATTACK_POS.include?(@result_arr.first)

        add_second_pos
        remove_lower_pos
        add_wb_to_fullback
        add_def_to_wingback
        process_am_w
        enforce_structure

        @result_arr
      end

      private

      def base_position_fallback
        primary = @base_positions&.filter_map { |p| Position::TM_POSITION_MAP[p] }&.first
        return [] unless primary

        result = [primary]
        result << WING_BACK if FULLBACK_POS.include?(primary)
        result
      end

      def prepare_analyzed_data
        @analyzed_data = if current_stat.values.sum < MIN_SEASON_NUMBER
                           two_seasons_stat
                         else
                           current_stat
                         end
      end

      def process_strikers
        return unless first_pos == STRIKER
        return unless both_seasons_counted?

        @result_arr = [FORWARD] unless striker_in_both_seasons?
      end

      def both_seasons_counted?
        current_stat.values.sum >= MIN_SEASON_NUMBER && previous_stat.values.sum >= MIN_SEASON_NUMBER
      end

      def striker_in_both_seasons?
        [current_stat, previous_stat].all? { |stat| stat.max_by { |_key, value| value }&.first == STRIKER }
      end

      def add_second_pos
        @result_arr << mantra_arr.second&.first if mantra_arr.second&.second.to_i >= (SECOND_COEFFICIENT * sum)
      end

      def remove_lower_pos
        return unless @result_arr[1]
        return if mantra_arr.first&.last == mantra_arr.second&.last

        @result_arr.pop(1) if other_line? || LOWER_POS_PAIRS.include?(@result_arr)
      end

      def add_wb_to_fullback
        @result_arr << WING_BACK if (@result_arr - FULLBACK_POS).empty?
      end

      def add_def_to_wingback
        return unless @result_arr == [WING_BACK]

        DEFENCE_POS.each do |pos|
          @result_arr << pos if two_seasons_stat[pos].to_i > MIN_DEF_NUMBER
        end
      end

      def process_am_w
        return if VIOLET_LINE_POS.exclude?(first_pos)

        matches = @analyzed_data[STRIKER].to_i + @analyzed_data[FORWARD].to_i
        if matches > (SECOND_COEFFICIENT * sum)
          @result_arr = [FORWARD]
        elsif matches > (LOW_COEFFICIENT * sum) && matches >= MIN_FW_MATCHES
          @result_arr[1] = FORWARD
        end
      end

      def enforce_structure
        return if @result_arr.size < 2
        return unless @result_arr[1] == STRIKER || line_gap > 1 || forbidden_pair?

        @result_arr = [@result_arr.first]
        add_wb_to_fullback
      end

      def forbidden_pair?
        first, second = @result_arr
        FORBIDDEN_PAIRS.fetch(first, []).include?(second) || FORBIDDEN_PAIRS.fetch(second, []).include?(first)
      end

      def line_gap
        (line(@result_arr[1]).to_i - line(@result_arr[0]).to_i).abs
      end

      def sum
        @sum ||= @analyzed_data.values.sum
      end

      def mantra_arr
        @mantra_arr ||= @analyzed_data.sort_by { |key, value| [-value, -line(key).to_i] }
      end

      def first_pos
        @first_pos ||= mantra_arr.first.first
      end

      def current_stat
        @current_stat ||= Players::Transfermarkt::PositionParser.call(player, current_year)
      end

      def previous_stat
        @previous_stat ||= Players::Transfermarkt::PositionParser.call(player, current_year - 1)
      end

      def two_seasons_stat
        @two_seasons_stat ||= current_stat.merge(previous_stat) { |_, cur, prev| cur + prev }
      end

      def other_line?
        (line(@result_arr[0]) > line(@result_arr[1])) || (line(@result_arr[1]) - line(@result_arr[0]) == 2)
      end

      def line(position)
        Position::LINE_VALUE[Position::HUMAN_MAP[position]]
      end
    end
  end
end
