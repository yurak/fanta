RSpec.describe PlayerAbsence do
  subject(:player_absence) { create(:player_absence) }

  describe 'Associations' do
    it { is_expected.to belong_to(:player) }

    it 'is the one absence of its player' do
      expect(player_absence.player.player_absence).to eq(player_absence)
    end

    it 'goes away with the player' do
      player_absence.player.destroy

      expect(described_class.exists?(player_absence.id)).to be(false)
    end
  end

  describe 'Enums' do
    it { is_expected.to define_enum_for(:kind).with_values(other: 0, injury: 1, suspension: 2) }
  end
end
