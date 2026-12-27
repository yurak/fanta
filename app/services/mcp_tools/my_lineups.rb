module McpTools
  class MyLineups < MCP::Tool
    TIME_FORMAT = '%Y-%m-%d %H:%M'.freeze
    NO_TOURS = 'No tours are open for lineups right now.'.freeze

    tool_name 'my_lineups'
    title 'My lineups'
    description "The signed-in manager's own MantraFootball lineups for every round that is currently open " \
                'for lineups: deadline, module, main squad with positions and bench in order. Also shows ' \
                "the teams whose lineup is not set yet. Rivals' lineups are never included."
    input_schema(properties: {})
    annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

    def self.call(server_context:)
      MCP::Tool::Response.new([{ type: 'text', text: new(server_context[:user]).text }])
    end

    def initialize(user)
      @user = user
    end

    def text
      entries = Lineups::Upcoming.call(user)
      return NO_TOURS if entries.empty?

      entries.map { |entry| entry_lines(entry).join("\n") }.join("\n\n")
    end

    private

    attr_reader :user

    def entry_lines(entry)
      [
        "#{entry.league.division_with_name} | round #{entry.tour.number} | #{deadline(entry.tour)}",
        "Team: #{entry.team.human_name.presence || entry.team.name}",
        *lineup_lines(entry.lineup)
      ]
    end

    def deadline(tour)
      time = tour.tournament_round.deadline
      return 'deadline not set' unless time

      "deadline #{local(time)} (#{user.iana_time_zone})"
    end

    def lineup_lines(lineup)
      return ['LINEUP NOT SET'] unless lineup

      edited_at = lineup.last_edited_at || lineup.updated_at
      ["Module: #{lineup.team_module.name} | last edited #{local(edited_at)}", *squad_lines(lineup)]
    end

    def squad_lines(lineup)
      main, subs = lineup.match_players.sort_by(&:id).partition(&:real_position)
      bench = subs.reject(&:not_in_squad?)

      ['Main:', *main.map { |match_player| "- #{position(match_player)} #{player(match_player)}" },
       'Bench:', *bench.map.with_index(1) { |match_player, index| "#{index}. #{player(match_player)}" }]
    end

    def position(match_player)
      names = match_player.real_position_arr
      names = names.map { |name| Slot::POS_MAPPING.fetch(name, name) } unless user.ital_pos_naming
      names.join('/')
    end

    def player(match_player)
      "#{match_player.player.full_name} (#{match_player.round_player.related_club.name})"
    end

    def local(time)
      user.local_time(time, TIME_FORMAT)
    end
  end
end
