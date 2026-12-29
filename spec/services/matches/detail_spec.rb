require 'rails_helper'

RSpec.describe Matches::Detail do
  let(:team) { create(:team, league: tour.league) }
  let(:rival) { create(:team, league: tour.league) }
  let(:match) { create(:match, :with_lineups_host_win, tour: tour, host: team, guest: rival) }
  let(:row) { described_class.call(match) }

  context 'when the round is closed' do
    let(:tour) { create(:closed_tour) }

    it 'fields eleven starters for each side' do
      expect([row.host.starters.size, row.guest.starters.size]).to eq [11, 11]
    end

    # Not a literal: total_score carries the league's defence bonus on top of
    # the eleven ratings, so pinning 88.0 here would pin that formula too.
    it 'scores the winning side above the losing one' do
      expect(row.host.score).to be > row.guest.score
    end

    it 'pairs each starter with the module slot of the same index' do
      expect(row.host.starters.map(&:match_player)).to all(be_a(MatchPlayer))
    end

    it 'lists every match of the round, flagging this one' do
      expect(row.round_matches.map(&:current)).to eq [true]
    end

    # Not a literal either: the bonus is a step function of the defenders'
    # average, and the two sides are built a whole point apart.
    it 'carries the defence bonus each side earned' do
      expect(row.host.defence_bonus).to be > row.guest.defence_bonus
    end

    # What the web shows in place of the bonuses while a player's own club has
    # yet to kick off: "H vs <crest>".
    context 'when a starter\'s club has a fixture of its own in the round' do
      let(:starter) { match.host_lineup.match_players.for_form.detect { |mp| mp.real_position.present? } }
      let!(:real_match) do
        create(:tournament_match, tournament_round: tour.tournament_round, guest_club: starter.player.club)
      end

      it 'names the opponent and which side of the tie he is on' do
        slotted = row.host.starters.detect { |fielded| fielded.match_player.id == starter.id }

        expect([slotted.fixture.home, slotted.fixture.opponent]).to eq [false, real_match.host_club]
      end
    end

    context 'when somebody is left out of the matchday squad' do
      before do
        create(:match_player, lineup: match.host_lineup, subs_status: :not_in_squad,
                              round_player: create(:round_player, tournament_round: tour.tournament_round))
      end

      it 'keeps him off the bench and in a group of his own' do
        expect([row.host.subs.map(&:match_player).map(&:subs_status).uniq,
                row.host.not_in_squad.size]).to eq [['initial'], 1]
      end
    end
  end

  # A lineup set before the deadline is a secret, and so is the score it would
  # produce: the web shows "vs" and the kickoff until the round locks, and
  # Tours::LineupRows withholds the same figures for the same reason. The
  # formation goes with them — 4-3-3 against 3-5-2 is itself a tell.
  context 'when the round has not reached its deadline' do
    let(:tour) { create(:set_lineup_tour) }

    it 'fields nobody' do
      expect([row.host.starters, row.guest.starters]).to eq [[], []]
    end

    it 'withholds the score, the goals, the formation and the defence bonus' do
      expect([row.host.score, row.host.goals, row.host.module_name, row.host.defence_bonus])
        .to eq [nil, nil, nil, nil]
    end

    it 'withholds the bench and the players left out of the squad' do
      expect([row.host.subs, row.host.not_in_squad]).to eq [[], []]
    end

    it 'withholds the scores of the other matches in the round too' do
      expect(row.round_matches.map { |strip| strip.host.score }).to eq [nil]
    end
  end
end
