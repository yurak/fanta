require 'rails_helper'

RSpec.describe Players::Transfermarkt::PositionMapper do
  describe '#call' do
    subject(:result) { described_class.new(player, year).call }

    let(:year) { 2023 }
    let(:player) { create(:player, tm_id: nil) }

    context 'without player' do
      let(:player) { nil }

      it 'returns empty array' do
        expect(result).to eq([])
      end
    end

    context 'when player without tm_id' do
      it 'returns empty array' do
        expect(result).to eq([])
      end
    end

    context 'with tm_id and without matches' do
      let(:player) { create(:player, tm_id: '14555') }

      before do
        allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year).and_return({})
        allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year - 1).and_return({})
      end

      it 'returns empty array' do
        expect(result).to eq([])
      end
    end

    context 'with matches on SS position' do
      let(:player) { create(:player, tm_id: '406040') }

      before do
        allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year).and_return({ 'ST' => 20 })
        allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year - 1).and_return({ 'FW' => 15 })
      end

      it 'returns position array' do
        expect(result).to contain_exactly('FW')
      end
    end

    context 'with RM played also on defence position' do
      let(:player) { create(:player, tm_id: '167491') }

      before do
        allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year)
                                                                       .and_return({ 'WB' => 20, 'RB' => 12 })
        allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year - 1).and_return({})
      end

      it 'returns position array' do
        expect(result).to contain_exactly('WB', 'RB')
      end
    end

    context 'with lower second position' do
      let(:player) { create(:player, tm_id: '88755') }

      before do
        allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year)
                                                                       .and_return({ 'AM' => 20, 'CM' => 10 })
        allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year - 1).and_return({})
      end

      it 'returns position array' do
        expect(result).to contain_exactly('AM')
      end
    end

    context 'with ST played on FW position in previous season' do
      let(:player) { create(:player, tm_id: '91845') }

      before do
        allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year).and_return({ 'ST' => 20 })
        allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year - 1).and_return({ 'FW' => 15 })
      end

      it 'returns position array' do
        expect(result).to contain_exactly('FW')
      end
    end

    context 'with AM or W played few matches on FW or ST position' do
      let(:player) { create(:player, tm_id: '144028') }

      before do
        allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year)
                                                                       .and_return({ 'W' => 20, 'FW' => 4 })
        allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year - 1).and_return({})
      end

      it 'returns position array' do
        expect(result).to contain_exactly('W', 'FW')
      end
    end

    context 'with AM or W played a lot matches on FW or ST position' do
      let(:player) { create(:player, tm_id: '392085') }

      before do
        allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year)
                                                                       .and_return({ 'W' => 25, 'FW' => 20 })
        allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year - 1).and_return({})
      end

      it 'returns position array' do
        expect(result).to contain_exactly('FW')
      end
    end

    context 'with ST and no previous season data' do
      let(:player) { create(:player, tm_id: '11001') }

      before do
        allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year).and_return({ 'ST' => 20 })
        allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year - 1).and_return({})
      end

      it 'returns ST' do
        expect(result).to contain_exactly('ST')
      end
    end

    context 'with ST in both current and previous season' do
      let(:player) { create(:player, tm_id: '11002') }

      before do
        allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year).and_return({ 'ST' => 20 })
        allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year - 1).and_return({ 'ST' => 15 })
      end

      it 'returns ST' do
        expect(result).to contain_exactly('ST')
      end
    end

    context 'with FW as primary position' do
      let(:player) { create(:player, tm_id: '11003') }

      before do
        allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year).and_return({ 'FW' => 20 })
        allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year - 1).and_return({})
      end

      it 'returns FW without processing second positions' do
        expect(result).to contain_exactly('FW')
      end
    end

    context 'with single RB position' do
      let(:player) { create(:player, tm_id: '11004') }

      before do
        allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year).and_return({ 'RB' => 20 })
        allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year - 1).and_return({})
      end

      it 'adds WB' do
        expect(result).to contain_exactly('RB', 'WB')
      end
    end

    context 'with WB without defence in two seasons' do
      let(:player) { create(:player, tm_id: '11005') }

      before do
        allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year).and_return({ 'WB' => 20 })
        allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year - 1).and_return({})
      end

      it 'returns only WB' do
        expect(result).to contain_exactly('WB')
      end
    end

    context 'with WB and CB played enough in two seasons' do
      let(:player) { create(:player, tm_id: '11006') }

      before do
        allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year).and_return({ 'WB' => 16 })
        allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year - 1).and_return({ 'CB' => 12 })
      end

      it 'adds CB' do
        expect(result).to contain_exactly('WB', 'CB')
      end
    end

    context 'with low current season matches, uses two seasons data' do
      let(:player) { create(:player, tm_id: '11007') }

      before do
        allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year).and_return({ 'W' => 8 })
        allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year - 1).and_return({ 'W' => 12 })
      end

      it 'merges both seasons' do
        expect(result).to contain_exactly('W')
      end
    end

    context 'when second position is on a lower line (other_line?)' do
      let(:player) { create(:player, tm_id: '12001') }

      shared_examples 'removes second position' do |first_pos, second_pos|
        context "with #{first_pos} + #{second_pos}" do
          before do
            allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year)
                                                                           .and_return({ first_pos => 20, second_pos => 10 })
            allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year - 1).and_return({})
          end

          it "returns only #{first_pos}" do
            expect(result).to contain_exactly(first_pos)
          end
        end
      end

      it_behaves_like 'removes second position', 'W', 'WB'
      it_behaves_like 'removes second position', 'W', 'CM'
      it_behaves_like 'removes second position', 'W', 'DM'
      it_behaves_like 'removes second position', 'DM', 'CB'
      it_behaves_like 'removes second position', 'AM', 'WB'
      it_behaves_like 'removes second position', 'AM', 'DM'
    end

    context 'with CM + DM (LOWER_POS_PAIRS match, same line)' do
      let(:player) { create(:player, tm_id: '12010') }

      before do
        allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year)
                                                                       .and_return({ 'CM' => 20, 'DM' => 10 })
        allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year - 1).and_return({})
      end

      it 'removes DM' do
        expect(result).to contain_exactly('CM')
      end
    end

    context 'with base_positions fallback (insufficient stats)' do
      subject(:result) { described_class.new(player, year, base_positions: base_positions).call }

      let(:player) { create(:player, tm_id: '20001') }

      before do
        allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year).and_return({})
        allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year - 1).and_return({})
      end

      context 'when base_positions is nil' do
        let(:base_positions) { nil }

        it 'returns empty array' do
          expect(result).to eq([])
        end
      end

      context 'when base_positions are all nil' do
        let(:base_positions) { [nil, nil, nil] }

        it 'returns empty array' do
          expect(result).to eq([])
        end
      end

      context 'when primary base position is a non-fullback (CB)' do
        let(:base_positions) { %w[CB DM] }

        it 'returns only the primary position' do
          expect(result).to eq(['CB'])
        end
      end

      context 'when primary base position is RB' do
        let(:base_positions) { ['RB'] }

        it 'returns RB and WB' do
          expect(result).to contain_exactly('RB', 'WB')
        end
      end

      context 'when primary base position is LB' do
        let(:base_positions) { ['LB'] }

        it 'returns LB and WB' do
          expect(result).to contain_exactly('LB', 'WB')
        end
      end

      context 'when primary base position is RW (maps to W via TM_POSITION_MAP)' do
        let(:base_positions) { %w[RW SS LW] }

        it 'maps RW to W and returns only W' do
          expect(result).to eq(['W'])
        end
      end

      context 'when primary base position is SS (maps to FW)' do
        let(:base_positions) { ['SS'] }

        it 'maps SS to FW' do
          expect(result).to eq(['FW'])
        end
      end

      context 'when sufficient stats exist, base_positions is ignored' do
        let(:base_positions) { ['CB', nil, nil] }

        before do
          allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year)
                                                                         .and_return({ 'DM' => 20 })
        end

        it 'uses stats, not base_positions' do
          expect(result).to contain_exactly('DM')
        end
      end
    end

    context 'with equal match counts on two positions (skips removal)' do
      let(:player) { create(:player, tm_id: '12011') }

      before do
        allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year)
                                                                       .and_return({ 'W' => 15, 'WB' => 15 })
        allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year - 1).and_return({})
      end

      it 'keeps both positions despite different lines' do
        expect(result).to contain_exactly('W', 'WB')
      end
    end
  end

  # Two Chapecoense players came back from TM with WB and ST level on appearances, and sort_by
  # alone decided which led. When WB won that toss the early return for an attacking first
  # position never fired, and the mapper answered ["WB", "ST"] — a pair that cannot exist, since
  # ST never shares a player with another position.
  describe 'equal match counts resolve to the higher position' do
    subject(:result) { described_class.call(player, year) }

    let(:year) { 2026 }
    let(:player) { create(:player, tm_id: '99001') }

    def stub_seasons(current, previous = {})
      allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year).and_return(current)
      allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year - 1).and_return(previous)
    end

    context 'with WB and ST level' do
      before { stub_seasons({ 'WB' => 13, 'ST' => 13, 'W' => 9 }, { 'WB' => 5 }) }

      it 'leads with the attacking position and leaves it alone' do
        expect(result).to eq(['ST'])
      end
    end

    context 'with WB and ST level and two full seasons behind' do
      before { stub_seasons({ 'WB' => 13, 'ST' => 13, 'W' => 9 }, { 'WB' => 20 }) }

      it 'steps the striker down to forward' do
        expect(result).to eq(['FW'])
      end
    end

    context 'with CB and AM level' do
      before { stub_seasons({ 'CB' => 10, 'AM' => 10 }) }

      it 'leads with the higher of the two' do
        expect(result.first).to eq('AM')
      end
    end
  end

  # A pair has to sit on the same line or on neighbouring ones. The heuristics above check that
  # only in `remove_lower_pos`, which bails out early on a tie and whose own test catches a gap of
  # exactly two, letting a wider one through. `enforce_structure` is what makes the rule hold.
  describe 'positions two or more lines apart' do
    subject(:result) { described_class.call(player, year) }

    let(:year) { 2026 }
    let(:player) { create(:player, tm_id: '99002') }

    def stub_seasons(current, previous = {})
      allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year).and_return(current)
      allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year - 1).and_return(previous)
    end

    context 'with LB and W, which are two lines apart' do
      before { stub_seasons({ 'LB' => 20, 'W' => 9 }) }

      it 'drops the winger' do
        expect(result).not_to include('W')
      end

      it 'still gives the full-back its wing-back, one line away' do
        expect(result).to contain_exactly('LB', 'WB')
      end
    end

    context 'with CB and FW, which are three lines apart' do
      before { stub_seasons({ 'CB' => 20, 'FW' => 9 }) }

      it 'keeps the primary position alone' do
        expect(result).to eq(['CB'])
      end
    end

    context 'with CM and W, which are neighbours' do
      before { stub_seasons({ 'CM' => 20, 'W' => 9 }) }

      it 'keeps both' do
        expect(result).to contain_exactly('CM', 'W')
      end
    end
  end

  # Rule 10 of the published algorithm: a player whose only position is LB or RB is given WB
  # automatically. `add_wb_to_fullback` runs before the structural trim, so a pair like LB+AM lost
  # its second position afterwards and was left as a bare full-back, which the rules do not allow.
  describe 'a full-back left alone by the structural trim' do
    subject(:result) { described_class.call(player, year) }

    let(:year) { 2026 }
    let(:player) { create(:player, tm_id: '99003') }

    before do
      allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year)
                                                                     .and_return('LB' => 20, 'AM' => 9)
      allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year - 1).and_return({})
    end

    it 'gets its wing-back back' do
      expect(result).to contain_exactly('LB', 'WB')
    end
  end

  # Blue holds two tiers of its own: WB and DM sit against the defence, CM in front of them. So a
  # pair may be one line apart and still impossible — CM beside a centre-back, or DM beside a
  # winger. W and WB stay allowed, which is why this is a list of pairs rather than a finer scale.
  describe 'pairs that cross the blue line internally' do
    subject(:result) { described_class.call(player, year) }

    let(:year) { 2026 }
    let(:player) { create(:player, tm_id: '99004') }

    def stub_seasons(current, previous = {})
      allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year).and_return(current)
      allow(Players::Transfermarkt::PositionParser).to receive(:call).with(player, year - 1).and_return(previous)
    end

    context 'with CB and CM' do
      before { stub_seasons({ 'CB' => 20, 'CM' => 9 }) }

      it 'keeps the defender alone' do
        expect(result).to eq(['CB'])
      end
    end

    context 'with CM and LB, the other way round' do
      before { stub_seasons({ 'CM' => 20, 'LB' => 9 }) }

      it 'keeps the midfielder alone' do
        expect(result).to eq(['CM'])
      end
    end

    context 'with DM and W' do
      before { stub_seasons({ 'DM' => 20, 'W' => 9 }) }

      it 'keeps the holding midfielder alone' do
        expect(result).to eq(['DM'])
      end
    end

    context 'with WB leading and W behind it, which stays allowed' do
      before { stub_seasons({ 'WB' => 20, 'W' => 9 }) }

      it 'keeps both' do
        expect(result).to contain_exactly('WB', 'W')
      end
    end

    context 'with CB leading and DM behind it, which stays allowed' do
      before { stub_seasons({ 'CB' => 20, 'DM' => 9 }) }

      it 'keeps both' do
        expect(result).to contain_exactly('CB', 'DM')
      end
    end
  end
end
