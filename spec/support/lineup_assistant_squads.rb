module LineupAssistantSquads
  def squad_player(team, *positions, **attributes)
    player = create(:player, **attributes)
    positions.each { |name| create(:player_position, player: player, position: Position.find_by!(name: name)) }
    create(:player_team, team: team, player: player)
    player
  end

  # one player per slot, each playing the slot's own position
  def formation_squad(team, team_module)
    team_module.slots.map { |slot| [slot, squad_player(team, slot.positions.first)] }
  end

  def payload_for(team_module, squad, reply: 'Field them', risks: [])
    {
      'reply' => reply,
      'formation' => team_module.name,
      'lineup' => squad.map { |slot, player| { 'slot' => slot.number, 'player_id' => player.id } },
      'risks' => risks
    }
  end
end

RSpec.configure do |config|
  config.include LineupAssistantSquads
end
