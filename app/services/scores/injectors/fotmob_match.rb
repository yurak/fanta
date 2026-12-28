module Scores
  module Injectors
    class FotmobMatch < BaseMatch
      PENALTY_KEY = 'penalty'.freeze
      CONFIRMED_LINEUP = 'standard'.freeze

      def initialize(match, run_mode: :final, budget: Scores::ScrapeBudget.new)
        super(match, run_mode: run_mode)
        @budget = budget
      end

      def data_available?
        match_data.present?
      end

      def scrape_health_failure?
        match_data.blank? && @scrape_failure != :not_found
      end

      private

      def refresh_schedule
        super
        sync_absences
      end

      def sync_absences
        return if match.tournament_round.tournament.national? || status['started'] || !correct_round?

        PlayerAbsences::Syncer.call(match, match_data.dig('content', 'lineup'))
      end

      def update_round_players
        if match.tournament_round.tournament.national?
          update_side(round_players.by_national_team(match.host_team_id), conceded_for(home: true))
          update_side(round_players.by_national_team(match.guest_team_id), conceded_for(home: false))
        else
          update_side(round_players.by_club(match.host_club_id), conceded_for(home: true))
          update_side(round_players.by_club(match.guest_club_id), conceded_for(home: false))
        end

        adopt_unlisted_players
      end

      def adopt_unlisted_players
        players_hash.values.dup.each do |player_data|
          side = lineup_sides[player_data[:fotmob_id]]
          next unless side

          player = Player.find_by(fotmob_id: player_data[:fotmob_id])
          next unless player && adoptable?(player, side)

          round_player = RoundPlayer.for_round(match.tournament_round, player)
          update_round_player(round_player, conceded_for(home: side == :home))
        end
      end

      def adoptable?(player, side)
        if match.tournament_round.tournament.national?
          team_id = side == :home ? match.host_team_id : match.guest_team_id
          player.national_team_id.nil? || player.national_team_id == team_id
        else
          club_id = side == :home ? match.host_club_id : match.guest_club_id
          player.club_id.nil? || player.club_id == club_id
        end
      end

      def lineup_sides
        @lineup_sides ||= parse_lineup_sides
      end

      def parse_lineup_sides
        lineup = match_data.dig('content', 'lineup') || {}
        return {} unless lineup['lineupType'] == CONFIRMED_LINEUP

        { home: 'homeTeam', away: 'awayTeam' }.each_with_object({}) do |(side, key), sides|
          side_fotmob_ids(lineup[key]).each { |id| sides[id] = side }
        end
      end

      def side_fotmob_ids(team)
        team ||= {}

        (Array(team['starters']) + Array(team['subs'])).filter_map { |player| player['id'].presence&.to_i }
      end

      def mark_squad
        ids = squad_fotmob_ids
        return if ids.empty?

        round_players.each do |round_player|
          next if round_player.in_squad?
          next if round_player.fotmob_id.blank?
          next unless ids.include?(round_player.fotmob_id.to_i)

          round_player.update(in_squad: true)
        end
      end

      def squad_fotmob_ids
        lineup_sides.keys.to_set
      end

      def conceded_for(home:)
        {
          total: home ? guest_result : host_result,
          minutes: goal_minutes_conceded_by(home: home),
          penalty_minutes: penalty_minutes_conceded_by(home: home)
        }
      end

      def update_side(players, conceded)
        players.each { |round_player| update_round_player(round_player, conceded) }
      end

      def update_round_player(round_player, conceded)
        player_data = players_hash[round_player.fotmob_id]
        return unless player_data

        round_player.update(round_player_params(round_player, player_data, conceded))

        players_hash.except!(round_player.fotmob_id)
      end

      def round_player_params(round_player, player_data, conceded)
        return { score: rating(player_data), in_squad: true } if round_player.manual_lock

        full_player_hash(round_player, player_data, conceded)
      end

      def full_player_hash(round_player, data, conceded)
        # Supported params:
        # rating goal assist yellow_card red_card missed_goals missed_penalty own_goal
        # saves failed_penalty caught_penalty conceded_penalty penalties_won scored_penalty
        played_minutes = live_played_minutes(data)
        penalty_goals = missed_penalty(round_player, data, conceded[:penalty_minutes])
        {
          score: rating(data), goals: stat_value(data, :goals), assists: stat_value(data, :assists),
          cleansheet: cleansheet?(round_player, conceded[:total].to_i, played_minutes,
                                  timing: cleansheet_timing(data, conceded[:minutes])),
          scored_penalty: stat_value(data, :scored_penalty), caught_penalty: stat_value(data, :caught_penalty),
          failed_penalty: stat_value(data, :failed_penalty),
          missed_goals: missed_goals_without_penalties(data, penalty_goals), missed_penalty: penalty_goals,
          own_goals: stat_value(data, :own_goals), saves: stat_value(data, :saves),
          played_minutes: played_minutes, yellow_card: data[:yellow_card], red_card: data[:red_card],
          conceded_penalty: stat_value(data, :conceded_penalty), penalties_won: stat_value(data, :penalties_won),
          in_squad: true
        }
      end

      def missed_goals_without_penalties(data, penalty_goals)
        [stat_value(data, :missed_goals).to_i - penalty_goals, 0].max
      end

      def missed_penalty(round_player, data, penalty_minutes)
        return 0 unless round_player.position_names.include?(Position::GOALKEEPER)

        from_stats = stat_value(data, :penalty_missed_goals).to_i
        return from_stats if from_stats.positive?

        # A keeper who was on the pitch is not necessarily the one who was beaten: after a red card
        # his own sub-off is not in the events, so his window stays open to the end of the match.
        # What he actually conceded is the ceiling.
        [penalties_while_on_pitch(data, penalty_minutes), stat_value(data, :missed_goals).to_i].min
      end

      def penalties_while_on_pitch(data, penalty_minutes)
        on_minute = data[:sub_in_minute].to_i
        off_minute = data[:sub_out_minute] || Float::INFINITY

        penalty_minutes.count { |minute| minute > on_minute && minute <= off_minute }
      end

      def live_played_minutes(data)
        return 0 if match_live?

        stat_value(data, :played_minutes)
      end

      def cleansheet_timing(data, conceded_minutes)
        { on_minute: data[:sub_in_minute], off_minute: data[:sub_out_minute], conceded_minutes: conceded_minutes }
      end

      def goal_minutes_conceded_by(home:)
        goal_minutes(goal_events, home: home)
      end

      def penalty_minutes_conceded_by(home:)
        goal_minutes(goal_events.select { |event| event['goalDescriptionKey'] == PENALTY_KEY }, home: home)
      end

      def goal_minutes(events, home:)
        events.reject { |event| event['isHome'] == home }.map { |event| event['time'].to_i + event['overloadTime'].to_i }
      end

      def goal_events
        @goal_events ||= match_events.select { |event| event['type'] == 'Goal' && !event['isPenaltyShootoutEvent'] }
      end

      def match_events
        match_data.dig('content', 'matchFacts', 'events', 'events') || []
      end

      def players_hash
        @players_hash ||= Scores::Injectors::FotmobPlayersData.call(match_data['content'])
      end

      def players_data_ready?
        return players_hash.values.any? { |data| data[:rating].to_f.positive? } if match_live?

        players_hash.values.any? { |data| data[:played_minutes].to_i.positive? }
      end

      def match_finished?
        correct_round? && !abandoned? && (status['started'] || status['awarded']) && status['finished']
      end

      def match_live?
        correct_round? && !abandoned? && (status['started'] || status['awarded']) && !status['finished']
      end

      def abandoned?
        status['cancelled'].present?
      end

      def live_minute
        return nil unless match_live?

        status.dig('liveTime', 'short').to_s[/\d+/]&.to_i
      end

      def kickoff_attributes
        return {} unless correct_round?
        return {} if status['matchDateTbd'] || status['utcTime'].blank?

        kickoff = DateTime.parse(status['utcTime']).utc
        { date: kickoff.strftime('%^b %e, %Y'), time: kickoff.strftime('%H:%M') }
      rescue ArgumentError
        {}
      end

      def correct_round?
        return true if match.tournament_round.tournament.skip_round_check?

        fetched_round_number == match.tournament_round.number
      end

      def fetched_round_number
        match_data.dig('general', 'leagueRoundName').to_i
      end

      def status
        @status ||= match_data.dig('header', 'status') || {}
      end

      def result
        @result ||= status['scoreStr'].split(' - ')
      end

      def host_result
        result[0]
      end

      def guest_result
        result[1]
      end

      def match_data
        return @match_data if defined?(@match_data)

        html = fetch_html
        @match_data = html ? JSON.parse(Nokogiri::HTML(html).css('#__NEXT_DATA__').text)['props']['pageProps'] : {}
      rescue JSON::ParserError, NoMethodError => e
        @scrape_failure = :health
        Rails.logger.warn("[live-scores] FotMob parse error for match #{match.id}: #{e.message}")
        @match_data = {}
      end

      def fetch_html
        page = FotmobPage.new(match, budget: @budget)
        html = page.html
        @scrape_failure = page.failure
        html
      end
    end
  end
end
