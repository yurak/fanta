RSpec.describe Slot do
  subject(:slot) { create(:slot) }

  describe 'Associations' do
    it { is_expected.to belong_to(:team_module) }
  end

  describe '#positions' do
    context 'without position' do
      it 'returns empty array' do
        expect(slot.positions).to eq([])
      end
    end

    context 'with single position' do
      let(:slot) { create(:slot, position: 'M') }

      it 'returns array with position' do
        expect(slot.positions).to eq(%w[M])
      end
    end

    context 'with multiple positions' do
      let(:slot) { create(:slot, position: 'M/C') }

      it 'returns array with positions' do
        expect(slot.positions).to eq(%w[M C])
      end
    end
  end

  describe '#positions_with_malus' do
    context 'without position' do
      it 'returns empty array' do
        expect(slot.positions_with_malus).to eq([])
      end
    end

    context 'with position' do
      let(:slot) { create(:slot, position: 'M') }

      it 'returns array with possible positions' do
        expect(slot.positions_with_malus).to eq(%w[M C E Dc])
      end
    end

    context 'with multiple positions' do
      let(:slot) { create(:slot, position: 'E/W') }

      it 'returns array with possible positions' do
        expect(slot.positions_with_malus).to eq(%w[E M C Dd Ds W T A Pc])
      end
    end
  end

  describe '.label' do
    it { expect(described_class.label(%w[M C], italian: false)).to eq('DM/CM') }
    it { expect(described_class.label(%w[M C], italian: true)).to eq('M/C') }
    it { expect(described_class.label([], italian: false)).to eq('') }
  end
end
