module Lineups
  class Draft
    Placement = Struct.new(:slot, :player, :malus)

    CODE_LENGTH = 12
    MAIN_SIZE = Lineup::MAX_PLAYED_PLAYERS

    def self.find_team(user, id)
      user.teams.find_by(id: id)
    end

    def self.find_tour(team, id)
      Tour.find_by(id: id, league_id: team.league_id)
    end

    def self.context_errors(user, team_id, tour_id)
      new(user, team_id: team_id, tour_id: tour_id).context_errors
    end

    def initialize(user, team_id:, tour_id:, **squad)
      @user = user
      @team_id = team_id
      @tour_id = tour_id
      @module_name = squad[:module_name]
      @main = Array(squad[:main]).map(&:to_i)
      @bench = Array(squad[:bench]).map(&:to_i)
    end

    def errors
      @errors ||= context_errors.presence || module_errors.presence || size_errors.presence ||
        squad_errors.presence || position_errors
    end

    def context_errors
      return ["Team #{team_id} was not found among your teams."] unless team
      return ["Tour #{tour_id} was not found in this team's league."] unless tour
      return ["Tour #{tour.id} is closed for lineups."] unless tour.set_lineup?
      return ['Fanta lineups can only be set on the site.'] if tour.fanta?

      []
    end

    def warnings
      [bench_keeper_warning, replacement_warning].compact
    end

    def code
      state = [team&.id, tour&.id, team_module&.id, main, bench,
               current_lineup&.id, current_lineup&.updated_at&.iso8601(6)]

      Digest::SHA256.hexdigest(state.to_json).first(CODE_LENGTH)
    end

    def main_slots
      return [] unless team_module

      team_module.slots.zip(main).filter_map { |slot, id| placement(slot, players_by_id[id]) }
    end

    def bench_players
      players_by_id.values_at(*bench).compact
    end

    def team
      return @team if defined?(@team)

      @team = self.class.find_team(user, team_id)
    end

    def tour
      return @tour if defined?(@tour)

      @tour = team && self.class.find_tour(team, tour_id)
    end

    def team_module
      return @team_module if defined?(@team_module)

      @team_module = TeamModule.includes(:slots).find_by(name: module_name)
    end

    def current_lineup
      return @current_lineup if defined?(@current_lineup)

      @current_lineup = tour && Lineup.find_by(team_id: team.id, tour_id: tour.id)
    end

    private

    attr_reader :user, :team_id, :tour_id, :module_name, :main, :bench

    def module_errors
      return [] if team_module

      ["Module \"#{module_name}\" does not exist. Available: #{TeamModule.pluck(:name).sort.join(', ')}"]
    end

    def size_errors
      bench_size = Lineup.new(team: team, tour: tour).players_count - MAIN_SIZE
      errors = []
      errors << "The main squad needs #{MAIN_SIZE} players, got #{main.size}." if main.size != MAIN_SIZE
      errors << "The bench needs #{bench_size} players, got #{bench.size}." if bench.size != bench_size
      errors
    end

    def squad_errors
      SquadCheck.call(team, tour, main + bench, players_by_id)
    end

    def position_errors
      main_slots.reject { |placement| fits?(placement.slot, placement.player) }.map { |placement| position_error(placement) }
    end

    def position_error(placement)
      player = placement.player
      slot = placement.slot

      "#{player.full_name} (#{player.id}) cannot play #{position_label(slot)} (slot #{slot.number})."
    end

    def fits?(slot, player)
      slot.positions_with_malus.intersect?(player.position_names)
    end

    def position_label(slot)
      names = slot.positions
      names = names.map { |name| Slot::POS_MAPPING.fetch(name, name) } unless user.ital_pos_naming
      names.join('/')
    end

    def placement(slot, player)
      return unless player

      Placement.new(slot, player, malus(slot, player))
    end

    def malus(slot, player)
      Scores::PositionMalus::Counter.call(slot.position, player.position_names) if fits?(slot, player)
    end

    def players_by_id
      @players_by_id ||= Player.where(id: main + bench).includes(:positions, :club).index_by(&:id)
    end

    def bench_keeper_warning
      first = players_by_id[bench.first]
      return if first.nil? || BenchKeeper.keeper?(first)

      'The first bench player is not a goalkeeper.'
    end

    def replacement_warning
      return unless current_lineup

      saved_at = current_lineup.last_edited_at || current_lineup.updated_at

      "This replaces the lineup saved at #{user.local_time(saved_at, McpTools::MyLineups::TIME_FORMAT)}."
    end
  end
end
