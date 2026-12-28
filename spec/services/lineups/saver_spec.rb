RSpec.describe Lineups::Saver do
  subject(:result) { save }

  let(:user) { create(:user) }
  let(:team) { create(:team, user: user, league: create(:active_league)) }
  let(:tour) { create(:set_lineup_tour, league: team.league) }
  let(:starters) do
    %i[por dc dc dc e e m c w_a w_a pc].map { |position| squad_player(position) }
  end
  let(:reserves) { [squad_player(:por), *Array.new(8) { squad_player(:c) }] }
  let(:attributes) do
    { team_id: team.id, tour_id: tour.id, module_name: '3-4-3', main: starters.map(&:id), bench: reserves.map(&:id) }
  end

  def squad_player(position)
    create(:player, :"with_pos_#{position}").tap { |player| team.players << player }
  end

  def code
    @code ||= fresh_code
  end

  def fresh_code
    Lineups::Draft.new(user, **attributes).code
  end

  def save(sent_code = code)
    described_class.call(user, attributes, sent_code)
  end

  def saved_rows(lineup)
    MatchPlayer.where(lineup_id: lineup.id).order(:id).map { |mp| [mp.real_position, mp.round_player.player_id] }
  end

  def expected_rows
    positions = TeamModule.find_by(name: '3-4-3').slots.map(&:position)

    (attributes[:main] + attributes[:bench]).map.with_index { |id, index| [positions[index], id] }
  end

  def row_ids
    MatchPlayer.order(:id).ids
  end

  def old_lineup
    @old_lineup ||= create(:lineup, team: team, tour: tour, creation_type: :copied,
                                    last_edited_at: Time.utc(2026, 12, 27, 19, 10)).tap do |lineup|
      [[reserves.first, nil], [starters.first, 'Por']].each { |player, position| old_row(lineup, player, position) }
    end
  end

  def old_row(lineup, player, position)
    create(:match_player, lineup: lineup, real_position: position,
                          round_player: RoundPlayer.for_round(tour.tournament_round, player))
  end

  describe 'a new lineup' do
    it { expect(result.errors).to eq([]) }
    it { expect(saved_rows(result.lineup)).to eq(expected_rows) }
    it { expect(saved_rows(result.lineup).size).to eq(20) }

    it 'is manual, with the chosen module' do
      lineup = result.lineup.reload

      expect([lineup.team, lineup.tour, lineup.team_module.name, lineup.creation_type])
        .to eq([team, tour, '3-4-3', 'manual'])
    end
  end

  describe 'replacing a lineup' do
    before { old_lineup }

    it 'keeps the id' do
      expect([result.lineup.id, Lineup.count]).to eq([old_lineup.id, 1])
    end

    it 'becomes a manual lineup of the new module, edited now' do
      lineup = result.lineup.reload

      expect([lineup.team_module.name, lineup.creation_type, lineup.last_edited_at])
        .to match(['3-4-3', 'manual', be_within(1.minute).of(Time.current)])
    end

    it 'drops the substitutions planned for the replaced rows' do
      old_lineup.update!(substitutes: [{ 'out' => 'Someone', 'in' => 'Another' }].to_json)

      expect(result.lineup.reload.substitutes).to be_nil
    end

    it 'restores the order when the old rows were created bench first' do
      expect(saved_rows(result.lineup)).to eq(expected_rows)
    end
  end

  describe 'refusals' do
    before do
      old_lineup
      code
    end

    def refused(sent_code = code)
      before = row_ids
      result = save(sent_code)

      [result.lineup, result.errors, row_ids == before]
    end

    def changed
      [nil, ['The lineup or its players changed since the check. Run check_lineup again.'], true]
    end

    it { expect(refused('000000000000')).to eq(changed) }
    it { expect(refused(nil)).to eq(changed) }

    it 'reports a tour locked after the check' do
      tour.locked!

      expect(refused).to eq([nil, ["Tour #{tour.id} is closed for lineups."], true])
    end

    it 'reports a player sold after the check' do
      team.players.delete(reserves.last)

      expect(refused).to eq([nil, ["Not in this team's squad: #{reserves.last.id}."], true])
    end

    it 'reports a missing tour' do
      attributes[:tour_id] = 0

      expect(refused).to eq([nil, ["Tour 0 was not found in this team's league."], true])
    end
  end

  describe 'a failure on the last row' do
    before do
      code
      allow(RoundPlayer).to receive(:for_round).and_call_original
    end

    def break_last_row
      allow(RoundPlayer).to receive(:for_round).with(anything, reserves.last).and_return(nil)
    end

    it 'creates nothing', :aggregate_failures do
      break_last_row

      expect { save }.to raise_error(ActiveRecord::RecordInvalid)
      expect([Lineup.count, MatchPlayer.count]).to eq([0, 0])
    end

    it 'keeps the replaced lineup as it was', :aggregate_failures do
      old_lineup
      before = [old_lineup.reload.attributes, row_ids]
      break_last_row

      expect { save(fresh_code) }.to raise_error(ActiveRecord::RecordInvalid)
      expect([old_lineup.reload.attributes, row_ids]).to eq(before)
    end
  end

  describe 'a primed query cache' do
    # raw_connection, because a write through ActiveRecord would clear the cache and prove nothing
    def lock_behind_the_cache
      Tour.connection.raw_connection.exec("UPDATE tours SET status = #{Tour.statuses[:locked]} WHERE id = #{tour.id}")
    end

    def save_after_priming
      ActiveRecord::Base.cache do
        Lineups::Draft.new(user, **attributes).tap { |draft| [draft.errors, code] }
        lock_behind_the_cache
        save
      end
    end

    it 'sees the tour locked after the earlier reads', :aggregate_failures do
      expect(save_after_priming.errors).to eq(["Tour #{tour.id} is closed for lineups."])
      expect(Lineup.count).to eq(0)
    end
  end

  describe 'the lock' do
    def statements(&)
      list = []
      ActiveSupport::Notifications.subscribed(->(*, payload) { list << payload[:sql] }, 'sql.active_record', &)
      list
    end

    it 'locks the tour before reading the team or the lineup' do
      code
      sql = statements { save }
      lock = sql.index { |statement| statement.match?(/FROM "tours" .*FOR UPDATE/) }

      expect(lock).to be < sql.index { |statement| statement.match?(/FROM "(teams|lineups)"/) }
    end
  end
end
