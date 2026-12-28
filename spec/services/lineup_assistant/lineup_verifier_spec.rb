RSpec.describe LineupAssistant::LineupVerifier do
  subject(:verifier) { described_class.new(team, tour, payload) }

  let(:team) { create(:team) }
  let(:tour) { create(:set_lineup_tour, league: team.league) }
  let(:team_module) { TeamModule.order(:id).first }
  let!(:squad) { formation_squad(team, team_module) }
  let(:payload) { payload_for(team_module, squad) }
  let(:goalkeeper) { squad.first.last }

  it 'accepts a full lineup' do
    expect(verifier.errors).to be_empty
  end

  it 'returns the lineup in slot order' do
    payload['lineup'].reverse!

    expect(verifier.lineup).to eq(squad.map do |slot, player|
      { 'slot' => slot.number, 'position' => slot.position, 'player_id' => player.id, 'malus' => 0.0 }
    end)
  end

  it 'counts the malus of a player out of position' do
    slot = team_module.slots.find { |s| s.positions == [Position::CENTER_BACK] }
    stopper = squad_player(team, Position::LEFT_BACK)
    payload['lineup'].find { |item| item['slot'] == slot.number }['player_id'] = stopper.id

    expect(verifier.lineup.find { |item| item['player_id'] == stopper.id }['malus']).to eq(Position::S_MALUS)
  end

  context 'with an empty lineup' do
    let(:payload) { { 'formation' => '', 'lineup' => [] } }

    it 'is valid and empty', :aggregate_failures do
      expect(verifier.errors).to be_empty
      expect(verifier).to be_empty
      expect(verifier.lineup).to eq([])
    end
  end

  it 'rejects an unknown formation' do
    payload['formation'] = '9-9-9'

    expect(verifier.errors).to contain_exactly('Formation "9-9-9" does not exist')
  end

  it 'rejects an unfilled slot' do
    payload['lineup'].pop

    expect(verifier.errors).to contain_exactly('Slot 11 must be filled exactly once')
  end

  it 'rejects a slot filled twice' do
    payload['lineup'] << { 'slot' => 1, 'player_id' => squad_player(team, Position::GOALKEEPER).id }

    expect(verifier.errors).to contain_exactly('Slot 1 must be filled exactly once')
  end

  it 'rejects a slot the formation does not have' do
    payload['lineup'] << { 'slot' => 12, 'player_id' => squad_player(team, Position::GOALKEEPER).id }

    expect(verifier.errors).to contain_exactly("Slot 12 is not part of formation #{team_module.name}")
  end

  it 'rejects a player of another squad' do
    stranger = create(:player, :with_pos_por)
    payload['lineup'].first['player_id'] = stranger.id

    expect(verifier.errors).to contain_exactly("Player #{stranger.id} is not in the squad")
  end

  it 'rejects a player used twice' do
    stopper = squad_player(team, Position::GOALKEEPER, Position::CENTER_BACK)
    slot = team_module.slots.find { |s| s.positions.include?(Position::CENTER_BACK) }
    payload['lineup'].first['player_id'] = stopper.id
    payload['lineup'].find { |item| item['slot'] == slot.number }['player_id'] = stopper.id

    expect(verifier.errors).to contain_exactly("Player #{stopper.id} is used more than once")
  end

  it 'rejects a player who may not play the slot' do
    striker = squad_player(team, Position::STRIKER)
    payload['lineup'].first['player_id'] = striker.id

    expect(verifier.errors).to contain_exactly("Player #{striker.id} cannot play in slot 1")
  end

  it 'rejects an absent player' do
    create(:player_absence, player: goalkeeper)

    expect(verifier.errors).to contain_exactly("Player #{goalkeeper.id} is unavailable")
  end

  it 'allows a player absent in another tournament only' do
    create(:player_absence, player: goalkeeper, tournament: create(:tournament))

    expect(verifier.errors).to be_empty
  end

  it 'allows a player whose absence is outdated' do
    create(:player_absence, player: goalkeeper, updated_at: 4.days.ago)

    expect(verifier.errors).to be_empty
  end
end
