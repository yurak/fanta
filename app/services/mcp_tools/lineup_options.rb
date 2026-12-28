module McpTools
  class LineupOptions < MCP::Tool
    tool_name 'lineup_options'
    title 'Lineup options'
    description "What a lineup for one of the manager's teams can be built from: the modules with their slots, " \
                'the squad with player ids, positions, clubs and opponents, and the bench size. Call my_lineups ' \
                'first for team_id and tour_id, then this, then check_lineup with player ids, never names.'
    input_schema(properties: DraftSchema::PROPERTIES.slice(:team_id, :tour_id), required: %w[team_id tour_id])
    annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

    def self.call(server_context:, team_id:, tour_id:)
      user = server_context[:user]
      errors = Lineups::Draft.context_errors(user, team_id, tour_id)
      text = errors.any? ? errors.join("\n") : new(user, team_id, tour_id).text

      MCP::Tool::Response.new([{ type: 'text', text: text }], error: errors.any?)
    end

    def initialize(user, team_id, tour_id)
      @user = user
      @team = Lineups::Draft.find_team(user, team_id)
      @tour = Lineups::Draft.find_tour(team, tour_id)
    end

    def text
      [
        DraftText.team_line(team, tour, user),
        sizes_line,
        'Modules:', *module_lines,
        'Squad:', *squad.map { |player| player_line(player) },
        shortage_line,
        DraftText::INJURIES
      ].compact.join("\n")
    end

    private

    attr_reader :user, :team, :tour

    def players_count
      @players_count ||= Lineup.new(team: team, tour: tour).players_count
    end

    def sizes_line
      "Main: #{Lineups::Draft::MAIN_SIZE} players in slot order. " \
        "Bench: #{players_count - Lineups::Draft::MAIN_SIZE} players in substitution order, a goalkeeper first."
    end

    def shortage_line
      return if squad.size >= players_count

      "The squad has #{squad.size} players, #{players_count} are needed: a lineup cannot be set."
    end

    def module_lines
      TeamModule.includes(:slots).order(:name).map do |team_module|
        "#{team_module.name}: #{team_module.slots.map { |slot| "#{slot.number} #{positions(slot.positions)}" }.join(', ')}"
      end
    end

    def squad
      @squad ||= team.players.includes(:positions, :club).to_a.uniq.sort_by { |player| sort_key(player) }
    end

    def sort_key(player)
      rank = player.position_names.filter_map { |name| Position::LIST.index(name) }.min || Position::LIST.size

      [rank, player.name, player.first_name.to_s]
    end

    def player_line(player)
      [player.id, player.full_name, positions(player.position_names), player.club.name, opponent(player)].join(' | ')
    end

    def positions(names)
      Slot.label(names, italian: user.ital_pos_naming)
    end

    def opponent(player)
      opponents.fetch(player.club_id, ['no match']).join(', ')
    end

    def opponents
      @opponents ||= matches.each_with_object({}) do |match, result|
        (result[match.host_club_id] ||= []) << "vs #{match.guest_club.name} (home)"
        (result[match.guest_club_id] ||= []) << "vs #{match.host_club.name} (away)"
      end
    end

    def matches
      tour.tournament_round.tournament_matches.includes(:host_club, :guest_club).order(:id)
    end
  end
end
