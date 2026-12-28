RSpec.describe Lineups::Draft do
  subject(:draft) { build_draft }

  let(:user) { create(:user) }
  let(:team) { create(:team, user: user, league: create(:active_league)) }
  let(:tour) { create(:set_lineup_tour, league: team.league) }
  # slots of 3-4-3: Por, Dc, Dc, Dc, E, E, M/C, C, W/A, W/A, A/Pc
  let(:starters) do
    %i[por dc dc dc e e m c w_a w_a pc].map { |position| squad_player(position) }
  end
  let(:reserves) { [squad_player(:por), *Array.new(8) { squad_player(:c) }] }
  let(:main) { starters.map(&:id) }
  let(:bench) { reserves.map(&:id) }

  def squad_player(position, **attributes)
    create(:player, :"with_pos_#{position}", **attributes).tap { |player| team.players << player }
  end

  def build_draft(**overrides)
    attributes = { team_id: team.id, tour_id: tour.id, module_name: '3-4-3', main: main, bench: bench }
    described_class.new(user, **attributes, **overrides)
  end

  def maignan(position = :por)
    @maignan ||= squad_player(position, first_name: 'Mike', name: 'Maignan')
  end

  def replaced(ids, index, id)
    ids.dup.tap { |copy| copy[index] = id }
  end

  def save_lineup
    create(:lineup, team: team, tour: tour, last_edited_at: Time.utc(2026, 12, 27, 19, 10))
  end

  describe 'a correct draft' do
    it { expect(draft.errors).to eq([]) }
    it { expect(draft.warnings).to eq([]) }
    it { expect(draft.main_slots.map { |p| [p.slot.number, p.player.id] }).to eq((1..11).zip(main)) }
    it { expect(draft.main_slots.map(&:malus)).to all(eq(0)) }
    it { expect(draft.bench_players.map(&:id)).to eq(bench) }
    it { expect(draft.current_lineup).to be_nil }
    it { expect([draft.team, draft.tour, draft.team_module.name]).to eq([team, tour, '3-4-3']) }
    it { expect(build_draft(main: main.map(&:to_s), bench: bench.map(&:to_s)).errors).to eq([]) }
  end

  describe 'a player out of his native position' do
    let(:main) { replaced(starters.map(&:id), 1, squad_player(:ds).id) }

    it { expect(draft.errors).to eq([]) }
    it { expect(draft.main_slots[1].malus).to eq(1.5) }
  end

  describe 'unknown keywords' do
    it { expect { build_draft(module: '3-4-3') }.to raise_error(ArgumentError) }
  end

  describe 'lookup refusals' do
    it 'refuses a missing team' do
      expect(build_draft(team_id: 0).errors).to eq(['Team 0 was not found among your teams.'])
    end

    it 'refuses a foreign team with the same message' do
      foreign = create(:team, :with_user)

      expect(build_draft(team_id: foreign.id).errors).to eq(["Team #{foreign.id} was not found among your teams."])
    end

    it 'refuses a tour of another league' do
      other = create(:set_lineup_tour)

      expect(build_draft(tour_id: other.id).errors).to eq(["Tour #{other.id} was not found in this team's league."])
    end

    it 'refuses a tour that is not open' do
      tour.locked!

      expect(draft.errors).to eq(["Tour #{tour.id} is closed for lineups."])
    end

    it 'refuses a fanta tour' do
      tour.tournament_round.tournament.fanta!

      expect(draft.errors).to eq(['Fanta lineups can only be set on the site.'])
    end

    it 'gives nothing else to print without raising' do
      draft = build_draft(team_id: 0, main: nil, bench: nil)

      expect([draft.main_slots, draft.bench_players, draft.warnings, draft.tour, draft.current_lineup]).to eq([[], [], [], nil, nil])
    end

    it 'still has a code' do
      expect(build_draft(team_id: 0).code).to match(/\A\h{12}\z/)
    end
  end

  describe '.context_errors' do
    it { expect(described_class.context_errors(user, team.id, tour.id)).to eq([]) }
    it { expect(described_class.context_errors(user, 0, tour.id)).to eq(['Team 0 was not found among your teams.']) }
    it { expect(described_class.context_errors(user, team.id, 0)).to eq(["Tour 0 was not found in this team's league."]) }
  end

  describe 'module and size refusals' do
    it 'reports the module before the sizes' do
      errors = build_draft(module_name: '9-9-9', main: nil, bench: nil).errors

      expect(errors).to contain_exactly(start_with('Module "9-9-9" does not exist.'))
    end

    it 'lists the modules when the name is unknown' do
      names = TeamModule.pluck(:name).sort.join(', ')

      expect(build_draft(module_name: '9-9-9').errors).to eq(["Module \"9-9-9\" does not exist. Available: #{names}"])
    end

    it 'counts the main squad' do
      expect(build_draft(main: main.first(10)).errors).to eq(['The main squad needs 11 players, got 10.'])
    end

    it 'counts the bench' do
      expect(build_draft(bench: bench.first(8)).errors).to eq(['The bench needs 9 players, got 8.'])
    end

    it 'reports both sizes at once' do
      errors = build_draft(main: nil, bench: nil).errors

      expect(errors).to eq(['The main squad needs 11 players, got 0.', 'The bench needs 9 players, got 0.'])
    end

    it 'does not raise on the readers when the sizes are wrong' do
      draft = build_draft(main: main.first(2), bench: nil)

      expect([draft.main_slots.size, draft.bench_players, draft.warnings]).to eq([2, [], []])
    end
  end

  describe 'an expanded tour' do
    let(:tour) { create(:set_lineup_tour, league: team.league, bench_status: :expanded) }
    let(:reserves) { [squad_player(:por), *Array.new(11) { squad_player(:c) }] }

    it { expect(draft.errors).to eq([]) }
    it { expect(build_draft(bench: bench.first(9)).errors).to eq(['The bench needs 12 players, got 9.']) }
  end

  describe 'squad refusals' do
    let(:main) { replaced(starters.map(&:id), 0, maignan.id) }

    it 'names a player used twice' do
      errors = build_draft(bench: replaced(bench, 1, maignan.id)).errors

      expect(errors).to eq(["Used more than once: Mike Maignan (#{maignan.id})."])
    end

    it 'names every player used twice' do
      errors = build_draft(bench: [*bench.first(7), main[0], main[1]]).errors

      expect(errors).to eq(["Used more than once: Mike Maignan (#{main[0]}), #{starters[1].full_name} (#{main[1]})."])
    end

    it 'gives only the ids of players outside the squad' do
      outsiders = create_list(:player, 2).map(&:id)
      errors = build_draft(bench: [*bench.first(7), *outsiders]).errors

      expect(errors).to eq(["Not in this team's squad: #{outsiders.join(', ')}."])
    end

    it 'does not name an outsider used twice' do
      id = create(:player).id
      errors = build_draft(bench: [*bench.first(7), id, id]).errors

      expect(errors).to eq(["Used more than once: #{id}.", "Not in this team's squad: #{id}."])
    end

    it 'gives the unknown ids alone' do
      errors = build_draft(bench: [*bench.first(8), 999_999]).errors

      expect(errors).to eq(['Unknown player ids: 999999.'])
    end

    it 'does not raise on the readers with an unknown id' do
      draft = build_draft(main: replaced(main, 0, 999_999), bench: replaced(bench, 0, nil))

      expect([draft.main_slots.size, draft.bench_players.size, draft.warnings]).to eq([10, 8, []])
    end

    it 'applies the national limits of the tour' do
      create_list(:national_match, 2, tournament_round: tour.tournament_round)

      expect(draft.errors).to eq(['The national team limits of this tour are not met.'])
    end
  end

  describe 'the order of squad and position refusals' do
    it 'reports only the squad, without the name of the outsider' do
      outsider = create(:player, :with_pos_pc, first_name: 'Rafael', name: 'Leao')
      errors = build_draft(main: replaced(main, 2, outsider.id)).errors

      expect(errors).to eq(["Not in this team's squad: #{outsider.id}."])
    end
  end

  describe 'position refusals' do
    let(:main) { replaced(starters.map(&:id), 2, maignan(:pc).id) }

    it { expect(draft.errors).to eq(["Mike Maignan (#{maignan.id}) cannot play CB (slot 3)."]) }

    it 'uses the Italian names when the user prefers them' do
      user.update!(ital_pos_naming: true)

      expect(draft.errors).to eq(["Mike Maignan (#{maignan.id}) cannot play Dc (slot 3)."])
    end

    # Position::MALUS has no goalkeeper row, so the counter cannot be asked about this slot
    it 'leaves the malus empty for a player who cannot take the slot' do
      main = replaced(replaced(starters.map(&:id), 0, starters[6].id), 6, starters[0].id)

      expect(build_draft(main: main).main_slots.first.malus).to be_nil
    end

    it 'lists every misplaced player' do
      swapped = replaced(replaced(starters.map(&:id), 0, starters[6].id), 6, starters[0].id)
      slots = build_draft(main: swapped).errors.map { |error| error[/cannot play .*/] }

      expect(slots).to eq(['cannot play GK (slot 1).', 'cannot play DM/CM (slot 7).'])
    end
  end

  describe 'warnings' do
    it 'warns when the bench does not start with a goalkeeper' do
      expect(build_draft(bench: bench.rotate).warnings).to eq(['The first bench player is not a goalkeeper.'])
    end

    it 'warns that the saved lineup is replaced, in the time of the user' do
      user.update!(time_zone: 'Kyiv')
      save_lineup

      expect(draft.warnings).to eq(['This replaces the lineup saved at 2026-12-27 21:10.'])
    end

    it 'gives both warnings' do
      save_lineup

      expect(build_draft(bench: bench.rotate).warnings.size).to eq(2)
    end
  end

  describe '#code' do
    def code
      @code ||= build_draft.code
    end

    it { expect(code).to match(/\A\h{12}\z/) }
    it { expect(build_draft.code).to eq(code) }
    it { expect(build_draft(bench: replaced(replaced(bench, 1, bench[2]), 2, bench[1])).code).not_to eq(code) }
    it { expect(build_draft(module_name: '3-4-1-2').code).not_to eq(code) }

    it 'changes when the current lineup is touched' do
      lineup = save_lineup
      before = build_draft.code
      lineup.update!(updated_at: 1.minute.from_now)

      expect(build_draft.code).not_to eq(before)
    end
  end

  describe 'queries' do
    let(:tour) { create(:set_lineup_tour, league: team.league, bench_status: :expanded) }

    def count_queries(&)
      queries = 0
      counter = ->(*, payload) { queries += 1 unless payload[:name] == 'SCHEMA' || payload[:cached] }
      ActiveSupport::Notifications.subscribed(counter, 'sql.active_record', &)
      queries
    end

    def queries_to_print
      ids = team.reload.player_ids - main
      draft = described_class.new(User.find(user.id), team_id: team.id, tour_id: tour.id, module_name: '3-4-3',
                                                      main: main, bench: ids.sort)
      count_queries { print_out(draft) }
    end

    def print_out(draft)
      [draft.errors, draft.warnings, draft.code]
      draft.main_slots.map { |p| [p.player.full_name, p.player.club.name, p.player.position_names] }
      draft.bench_players.map { |player| [player.full_name, player.club.name] }
    end

    it 'does not grow with the squad' do
      reserves
      twenty = queries_to_print
      6.times { squad_player(:c) }

      expect(queries_to_print).to eq(twenty)
    end
  end
end
