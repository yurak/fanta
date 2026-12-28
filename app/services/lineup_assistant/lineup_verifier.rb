module LineupAssistant
  class LineupVerifier
    delegate :empty?, to: :items

    def initialize(team, tour, payload)
      @team = team
      @tour = tour
      @formation = payload['formation']
      @items = payload['lineup']
    end

    def errors
      return [] if empty?
      return ["Formation \"#{formation}\" does not exist"] unless team_module

      slot_errors + player_errors
    end

    def lineup
      return [] if empty? || errors.any?

      items.sort_by { |item| item['slot'] }.map { |item| lineup_item(item) }
    end

    private

    attr_reader :team, :tour, :formation, :items

    def team_module
      return @team_module if defined?(@team_module)

      @team_module = TeamModule.includes(:slots).find_by(name: formation)
    end

    def slots
      @slots ||= team_module.slots.index_by(&:number)
    end

    def players
      @players ||= team.players.includes(:positions, :player_absences).index_by(&:id)
    end

    def slot_errors
      filled = items.pluck('slot').tally

      unknown = (filled.keys - slots.keys).map { |number| "Slot #{number} is not part of formation #{formation}" }
      miscounted = slots.keys.reject { |number| filled[number] == 1 }

      unknown + miscounted.map { |number| "Slot #{number} must be filled exactly once" }
    end

    def player_errors
      repeated = items.pluck('player_id').tally.select { |_, count| count > 1 }.keys

      repeated.map { |id| "Player #{id} is used more than once" } + items.filter_map { |item| item_error(item) }
    end

    def item_error(item)
      id = item['player_id']
      player = players[id]
      return "Player #{id} is not in the squad" unless player
      return "Player #{id} is unavailable" if player.current_absence(tour.tournament_round.tournament_id)

      slot = slots[item['slot']]
      "Player #{id} cannot play in slot #{slot.number}" if slot && !slot.positions_with_malus.intersect?(player.position_names)
    end

    def lineup_item(item)
      slot = slots.fetch(item['slot'])
      player = players.fetch(item['player_id'])
      malus = Scores::PositionMalus::Counter.call(slot.position, player.position_names)

      { 'slot' => slot.number, 'position' => slot.position, 'player_id' => player.id, 'malus' => malus.to_f }
    end
  end
end
