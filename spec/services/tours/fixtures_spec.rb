RSpec.describe Tours::Fixtures do
  subject(:fixtures) { described_class.call(tour) }

  let(:tour) { create(:closed_tour) }
  let(:round) { tour.tournament_round }

  context 'with a round of clubs' do
    let!(:late) { create(:tournament_match, tournament_round: round, date: '2026-01-02', time: '20:00') }
    let!(:early) { create(:tournament_match, tournament_round: round, date: '2026-01-02', time: '17:00') }

    it 'orders the round by kick-off' do
      expect(fixtures).to eq [early, late]
    end
  end

  context 'with a round of national teams' do
    let!(:late) { create(:national_match, tournament_round: round, date: '2026-01-02', time: '20:00') }
    let!(:early) { create(:national_match, tournament_round: round, date: '2026-01-02', time: '17:00') }

    # A national round keeps its matches in another table, so reading
    # tournament_matches alone leaves such a tour with an empty page.
    it 'reads the national matches instead' do
      expect(fixtures).to eq [early, late]
    end
  end
end
