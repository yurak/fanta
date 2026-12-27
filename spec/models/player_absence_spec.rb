RSpec.describe PlayerAbsence do
  subject(:player_absence) { create(:player_absence) }

  describe 'Associations' do
    it { is_expected.to belong_to(:player) }
    it { is_expected.to belong_to(:tournament) }

    it 'is one of its player per tournament' do
      expect { create(:player_absence, player: player_absence.player) }.to raise_error(ActiveRecord::RecordNotUnique)
    end

    it 'goes away with the tournament' do
      absence = create(:player_absence, tournament: create(:tournament))
      absence.tournament.destroy

      expect(described_class.exists?(absence.id)).to be(false)
    end

    it 'goes away with the player' do
      player_absence.player.destroy

      expect(described_class.exists?(player_absence.id)).to be(false)
    end
  end

  describe 'Freshness' do
    it 'is current within three days of the last check', :aggregate_failures do
      player_absence.update!(updated_at: 3.days.ago + 1.minute)

      expect(player_absence).to be_current
      expect(described_class.current).to include(player_absence)
    end

    it 'is outdated after three days', :aggregate_failures do
      player_absence.update!(updated_at: 3.days.ago - 1.minute)

      expect(player_absence).not_to be_current
      expect(described_class.current).to be_empty
    end
  end

  describe 'Enums' do
    it { is_expected.to define_enum_for(:kind).with_values(other: 0, injury: 1, suspension: 2) }
  end
end
