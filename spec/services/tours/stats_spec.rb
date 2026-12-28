RSpec.describe Tours::Stats do
  subject(:stats) { described_class.call(tour) }

  describe 'best picks' do
    let(:tour) { create(:closed_tour) }
    let!(:lineup) { create(:lineup, :with_team_and_score_seven, tour: tour) }
    let(:star) { lineup.match_players.main.first }

    before { star.round_player.update(score: 9.0) }

    it 'puts the best fielded player first' do
      expect(stats.best_picks.first).to eq star
    end

    it 'takes five of them' do
      expect(stats.best_picks.size).to eq described_class::TOP_PICKS
    end

    it 'leaves out the players left on the bench' do
      expect(stats.best_picks.map(&:real_position)).to all(be_present)
    end

    context 'when the round has not reached its deadline' do
      let(:tour) { create(:set_lineup_tour) }

      it 'has none, as the scores are not in yet' do
        expect(stats.best_picks).to eq []
      end
    end

    context 'with a fanta league' do
      before { tour.tournament_round.tournament.update(mode: :fanta) }

      it 'has none: the block belongs to mantra alone' do
        expect(stats.best_picks).to eq []
      end
    end
  end

  describe 'fixtures' do
    let(:tour) { create(:closed_tour) }
    let(:round) { tour.tournament_round }
    let!(:late) { create(:tournament_match, tournament_round: round, date: '2026-01-02', time: '20:00') }
    let!(:early) { create(:tournament_match, tournament_round: round, date: '2026-01-02', time: '17:00') }

    it 'orders the round by kick-off' do
      expect(stats.fixtures).to eq [early, late]
    end

    context 'with a fanta league' do
      before { round.tournament.update(mode: :fanta) }

      # The fanta page draws the fixtures itself, at the top, so the stats
      # tail would be showing them a second time.
      it 'has none: the tour payload carries them there' do
        expect(stats.fixtures).to eq []
      end
    end
  end

  describe 'standings' do
    let(:tour) { create(:closed_tour) }
    let(:round) { tour.tournament_round }
    let(:club) { create(:club) }
    let!(:second) { create(:standing, tournament: round.tournament, season: round.season, position: 2) }
    let!(:first) { create(:standing, tournament: round.tournament, season: round.season, position: 1, club: club) }

    it 'orders the table by position' do
      expect(stats.standings.map(&:standing)).to eq [first, second]
    end

    it 'marks no club while nothing is being played' do
      expect(stats.standings.map(&:live_result)).to all(be_nil)
    end

    context 'when a club of the table is playing' do
      before do
        create(:tournament_match, tournament_round: round, host_club: club,
                                  host_score: 2, guest_score: 1, status: :live)
      end

      it 'marks the club that is leading' do
        expect(stats.standings.first.live_result).to eq 'win'
      end
    end

    context 'with a tournament we hold no table for' do
      let!(:second) { nil }
      let!(:first) { nil }

      it 'has none' do
        expect(stats.standings).to eq []
      end
    end
  end
end
