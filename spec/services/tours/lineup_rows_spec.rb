RSpec.describe Tours::LineupRows do
  subject(:rows) { described_class.call(tour) }

  let(:league) { create(:league) }
  let!(:teams) { create_list(:team, 3, league: league) }

  context 'when the deadline has not passed' do
    let(:tour) { create(:set_lineup_tour, league: league) }
    let!(:lineup) { create(:lineup, tour: tour, team: teams.second) }

    it 'names every squad of the league' do
      expect(rows.map(&:team)).to eq teams
    end

    it 'points at the lineup of the squad that set one' do
      expect(rows.map(&:lineup_id)).to eq [nil, lineup.id, nil]
    end

    it 'scores nobody yet' do
      expect(rows.map(&:score)).to all(be_nil)
    end
  end

  context 'when the round has not opened yet' do
    let(:tour) { create(:tour, league: league, status: :inactive) }

    # Nobody can have set a lineup for a round that is not open, so the block
    # is not drawn at all -- counting the league out row by row would be a
    # hundred objects the reader never sees.
    it 'names nobody' do
      expect(rows).to eq []
    end
  end

  context 'when the round is over' do
    let(:tour) { create(:closed_tour, league: league) }
    let!(:runner_up) { create(:lineup, tour: tour, team: teams.first, final_score: 50.5) }
    let!(:winner) { create(:lineup, tour: tour, team: teams.second, final_score: 70.5) }

    it 'ranks the squads that played by score' do
      expect(rows.first(2).map(&:team)).to eq [winner.team, runner_up.team]
    end

    it 'carries the score of each' do
      expect(rows.first(2).map(&:score)).to eq [70.5, 50.5]
    end

    it 'puts a squad that fielded nobody at the back' do
      expect(rows.last.team).to eq teams.third
    end

    it 'leaves that squad without a score' do
      expect(rows.last.score).to be_nil
    end
  end
end
