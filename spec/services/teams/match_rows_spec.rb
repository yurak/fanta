require 'rails_helper'

describe Teams::MatchRows do
  let(:league) { create(:league) }
  let(:team) { create(:team, league: league) }
  let(:rival) { create(:team, league: league) }
  let(:row) { described_class.call(team).first }

  describe '.call' do
    context 'when the round has been played' do
      let(:tour) { create(:closed_tour, league: league) }

      before { create(:match, :with_lineups_host_win, tour: tour, host: team, guest: rival) }

      it 'reports the match from the team\'s own side' do
        expect([row.home, row.opponent]).to eq [true, rival]
      end

      it 'reports the win' do
        expect([row.goals > row.opponent_goals, row.result]).to eq [true, 'W']
      end
    end

    context 'when the deadline has not passed' do
      let(:tour) { create(:set_lineup_tour, league: league) }

      before { create(:match, :with_lineups, tour: tour, host: team, guest: rival) }

      # A lineup set before the deadline is a secret: the web's team page prints
      # "vs" and the kickoff date for such a round and nothing else, and
      # Tours::LineupRows withholds the score for the same reason. A nought
      # would be just as wrong — it would say the opponent has fielded nobody —
      # so the fields stay absent until the round locks.
      it 'reports no score for either side' do
        expect([row.score, row.opponent_score]).to eq [nil, nil]
      end

      it 'reports no goals and no result' do
        expect([row.goals, row.opponent_goals, row.result]).to eq [nil, nil, nil]
      end
    end

    context 'when the team plays in another league too' do
      let(:tour) { create(:closed_tour, league: league) }
      let(:other_tour) { create(:closed_tour) }

      before do
        create(:match, tour: tour, host: team, guest: rival)
        create(:match, tour: other_tour, host: team, guest: rival)
      end

      it 'returns only the asked league' do
        expect(described_class.call(team, other_tour.league_id).map { |r| r.tour.id })
          .to eq [other_tour.id]
      end
    end
  end
end
