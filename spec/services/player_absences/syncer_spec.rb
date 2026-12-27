RSpec.describe PlayerAbsences::Syncer do
  subject(:sync) { described_class.call(match, lineup) }

  let(:match) { create(:tournament_match) }
  let(:player) { create(:player, club: match.host_club, fotmob_id: 123) }
  let(:lineup) { lineup_with(home: [injury(123)]) }

  def injury(id, expected_return: 'Late March 2027')
    { 'id' => id, 'name' => 'Christian Burgess',
      'unavailability' => { 'injuryId' => 2, 'type' => 'injury', 'expectedReturn' => expected_return } }
  end

  def suspension(id)
    { 'id' => id, 'name' => 'Luca Schelfhout',
      'unavailability' => { 'type' => 'suspension', 'expectedReturn' => 'Late December 2026',
                            'expectedReturnDate' => '2026-12-27T18:30:00Z' } }
  end

  def lineup_with(home: [], away: [])
    { 'homeTeam' => { 'id' => 1, 'unavailable' => home }, 'awayTeam' => { 'id' => 2, 'unavailable' => away } }
  end

  context 'with an injured player' do
    before { player }

    it { is_expected.to be(true) }

    it 'marks the match as checked' do
      sync

      expect(match.reload.absences_checked_at).to be_within(1.minute).of(Time.current)
    end

    it 'stores the injury with the expected return' do
      sync

      expect(player.player_absences.sole).to have_attributes(kind: 'injury', expected_return: 'Late March 2027')
    end
  end

  context 'with a suspended player' do
    let(:lineup) { lineup_with(away: [suspension(123)]) }

    it 'stores the suspension' do
      player
      sync

      expect(player.player_absences.sole).to have_attributes(kind: 'suspension', expected_return: 'Late December 2026')
    end
  end

  context 'with a suspension without a return date' do
    let(:lineup) do
      lineup_with(home: [{ 'id' => 123, 'unavailability' => { 'type' => 'suspension', 'expectedReturn' => nil } }])
    end

    it 'stores a blank expected return' do
      player
      sync

      expect(player.player_absences.sole).to have_attributes(kind: 'suspension', expected_return: '')
    end
  end

  # FotMob lists suspensions per competition
  context 'when the player is suspended in another tournament' do
    let!(:elsewhere) { create(:player_absence, player: player, tournament: create(:tournament), kind: :suspension) }

    it 'keeps that suspension when this page lists nobody' do
      described_class.call(match, lineup_with)

      expect(PlayerAbsence.all).to contain_exactly(elsewhere)
    end

    it 'stores the absence of this tournament next to it' do
      sync

      expect(player.player_absences.pluck(:tournament_id, :kind))
        .to contain_exactly([elsewhere.tournament_id, 'suspension'], [match.tournament_round.tournament_id, 'injury'])
    end
  end

  context 'with a type we do not know' do
    let(:lineup) { lineup_with(home: [{ 'id' => 123, 'unavailability' => { 'type' => 'internationalDuty' } }]) }

    it 'stores it as other with a blank expected return' do
      player
      sync

      expect(player.player_absences.sole).to have_attributes(kind: 'other', expected_return: '')
    end
  end

  context 'when the player already has an absence' do
    let!(:absence) { create(:player_absence, player: player, kind: :suspension, expected_return: 'Unknown') }

    it 'changes the existing row' do
      sync

      expect(absence.reload).to have_attributes(kind: 'injury', expected_return: 'Late March 2027')
    end

    it 'does not add a second row' do
      expect { sync }.not_to change(PlayerAbsence, :count)
    end
  end

  # the page shows updated_at as "checked at", so it has to move even when nothing changed
  context 'when the absence is unchanged' do
    let!(:absence) { create(:player_absence, player: player, updated_at: 2.days.ago) }

    it 'moves updated_at' do
      sync

      expect(absence.reload.updated_at).to be_within(1.minute).of(Time.current)
    end
  end

  context 'when a player is no longer listed' do
    let(:lineup) { lineup_with }
    let!(:host_absence) { create(:player_absence, player: create(:player, club: match.host_club)) }
    let!(:guest_absence) { create(:player_absence, player: create(:player, club: match.guest_club)) }
    let!(:third_absence) { create(:player_absence, player: create(:player, club: create(:club))) }

    it 'removes the rows of both clubs and keeps the third one' do
      sync

      expect(PlayerAbsence.all).to contain_exactly(third_absence)
    end

    context 'with sides without the unavailable key' do
      let(:lineup) { { 'homeTeam' => { 'id' => 1 }, 'awayTeam' => { 'id' => 2 } } }

      it 'counts nobody as missing' do
        sync

        expect(PlayerAbsence.where(id: [host_absence.id, guest_absence.id])).to be_empty
      end
    end
  end

  context 'without data' do
    let!(:absence) { create(:player_absence, player: player) }

    [
      nil,
      {},
      { 'homeTeam' => { 'id' => 1 } },
      { 'awayTeam' => { 'id' => 2 } },
      { 'homeTeam' => {}, 'awayTeam' => { 'id' => 2 } },
      { 'homeTeam' => { 'id' => 1 }, 'awayTeam' => nil }
    ].each do |data|
      context "with the lineup #{data.inspect}" do
        let(:lineup) { data }

        it { is_expected.to be(false) }

        it 'deletes nothing' do
          sync

          expect(PlayerAbsence.all).to contain_exactly(absence)
        end

        it 'does not count the match as checked' do
          sync

          expect(match.reload.absences_checked_at).to be_nil
        end
      end
    end
  end

  context 'when the sides are swapped relative to host and guest' do
    let(:guest_player) { create(:player, club: match.guest_club, fotmob_id: 124) }
    let(:lineup) { lineup_with(home: [suspension(124)], away: [injury(123)]) }

    it 'stores both absences' do
      player
      guest_player
      sync

      expect(PlayerAbsence.pluck(:player_id, :kind)).to contain_exactly([player.id, 'injury'], [guest_player.id, 'suspension'])
    end
  end

  context 'with a listed player of another club of ours' do
    let(:player) { create(:player, club: create(:club), fotmob_id: 123) }

    it 'stores the absence' do
      player
      sync

      expect(player.player_absences).to be_present
    end
  end

  context 'with fotmob ids we do not know' do
    let(:lineup) { lineup_with(home: [injury(999)]) }

    it 'ignores them' do
      player

      expect { sync }.not_to change(PlayerAbsence, :count)
    end
  end
end
