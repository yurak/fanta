RSpec.describe Lineup do
  subject(:lineup) { create(:lineup, :with_match) }

  let(:lineup_team) { create(:lineup, :with_match_players) }
  let(:lineup_team_score_five) { create(:lineup, :with_team_and_score_five) }
  let(:lineup_team_score_seven) { create(:lineup, :with_team_and_score_seven) }
  let(:lineup_team_score_eight) { create(:lineup, :with_team_and_score_eight) }

  describe 'Validations' do
    # A second lineup for the same team and tour is never a legitimate record: both the site and the
    # MCP saver read "the" lineup of a tour, and with two rows Postgres decides which one that is.
    it 'refuses a second lineup for the same team and tour' do
      first = create(:lineup)
      second = described_class.new(team: first.team, tour: first.tour, team_module: first.team_module)

      expect(second).not_to be_valid
    end

    it 'allows the same team a lineup in another tour' do
      first = create(:lineup)
      other = described_class.new(team: first.team, tour: create(:tour), team_module: first.team_module)

      expect(other).to be_valid
    end
  end

  describe 'Associations' do
    it { is_expected.to belong_to(:team_module) }
    it { is_expected.to belong_to(:team) }
    it { is_expected.to belong_to(:tour) }
    it { is_expected.to have_many(:match_players).dependent(:destroy) }
    it { is_expected.to accept_nested_attributes_for(:match_players) }
    it { is_expected.to delegate_method(:slots).to(:team_module) }
    it { is_expected.to delegate_method(:tournament_round).to(:tour) }
    it { is_expected.to delegate_method(:league).to(:team) }
  end

  describe '#total_score' do
    context 'when scores are too small for defense bonus' do
      it 'returns sum of players scores' do
        expect(lineup_team_score_five.total_score).to eq(55)
      end
    end

    context 'when scores are sufficient for defense bonus' do
      it 'returns sum of players scores defense bonus' do
        expect(lineup_team_score_eight.total_score).to eq(93)
      end
    end
  end

  describe '#current_score' do
    context 'when scores are too small for defense bonus' do
      it 'returns sum of players scores' do
        expect(lineup_team_score_five.current_score).to eq(55)
      end
    end

    context 'when scores are sufficient for defense bonus' do
      it 'returns sum of players scores defense bonus' do
        expect(lineup_team_score_eight.current_score).to eq(93)
      end
    end
  end

  describe '#defence_bonus' do
    context 'when league with default bonus range and small scores' do
      it 'returns zero' do
        expect(lineup_team_score_five.defence_bonus).to eq(0)
      end
    end

    context 'when league with default bonus range and middle scores' do
      it 'returns minimal bonus' do
        lineup_team_score_seven_default = create(:lineup, :with_team_and_score_seven)

        expect(lineup_team_score_seven_default.defence_bonus).to eq(1)
      end
    end

    context 'when league with default bonus range and large scores' do
      it 'returns maximum bonus' do
        expect(lineup_team_score_eight.defence_bonus).to eq(5)
      end
    end

    context 'when league with custom bonus range and small scores' do
      let(:lineup_team_score_six_custom) { create(:lineup, :with_team_and_score_six, :league_with_custom_bonus) }

      it 'returns zero' do
        expect(lineup_team_score_six_custom.defence_bonus).to eq(0)
      end
    end

    context 'when league with custom bonus range and middle scores' do
      let(:lineup_team_score_seven_custom) { create(:lineup, :with_team_and_score_seven, :league_with_custom_bonus) }

      it 'returns minimal bonus' do
        expect(lineup_team_score_seven_custom.defence_bonus).to eq(1)
      end
    end

    context 'when league with custom bonus range and large scores' do
      let(:lineup_team_score_eight_custom) { create(:lineup, :with_team_and_score_eight, :league_with_custom_bonus) }

      it 'returns maximum bonus' do
        expect(lineup_team_score_eight_custom.defence_bonus).to eq(5)
      end
    end
  end

  describe '#goals' do
    context 'when total_score less than minimum' do
      it 'returns zero' do
        expect(lineup_team_score_five.goals).to eq(0)
      end
    end

    context 'when total_score more than minimum' do
      it 'returns goals number' do
        expect(lineup_team_score_seven.goals).to eq(1)
      end
    end

    context 'with lineup final_goals' do
      let(:lineup_team) { create(:lineup, :with_match_players, final_goals: 3) }

      it 'returns final_goals' do
        expect(lineup_team.goals).to eq(3)
      end
    end
  end

  describe '#live_goals' do
    context 'when total_score less than minimum' do
      it 'returns zero' do
        expect(lineup_team_score_five.live_goals).to eq(0)
      end
    end

    context 'when total_score more than minimum' do
      it 'returns goals number' do
        expect(lineup_team_score_seven.live_goals).to eq(1)
      end
    end

    context 'with lineup final_goals' do
      let(:lineup_team) { create(:lineup, :with_match_players, final_goals: 3) }

      it 'returns live goals' do
        expect(lineup_team.live_goals).to eq(0)
      end
    end
  end

  describe '#match' do
    it 'returns lineup match' do
      expect(lineup.match.class).to eq(Match)
    end
  end

  describe '#result' do
    context 'when opponent has better result' do
      let(:lineup_with_opponent) { create(:lineup, :with_team_and_score_six, :with_match_and_opponent_lineup) }

      it 'returns L' do
        expect(lineup_with_opponent.result).to eq('L')
      end
    end

    context 'when opponent has the same result' do
      let(:lineup_with_opponent) { create(:lineup, :with_team_and_score_seven, :with_match_and_opponent_lineup) }

      it 'returns D' do
        expect(lineup_with_opponent.result).to eq('D')
      end
    end

    context 'when opponent has worst result' do
      let(:lineup_with_opponent) { create(:lineup, :with_team_and_score_eight, :with_match_and_opponent_lineup) }

      it 'returns W' do
        expect(lineup_with_opponent.result).to eq('W')
      end
    end
  end

  describe '#completed?' do
    context 'when less than 11 main players have score' do
      it 'returns false' do
        expect(lineup_team.completed?).to be(false)
      end
    end

    context 'when all 11 main players have score' do
      it 'returns true' do
        expect(lineup_team_score_seven.completed?).to be(true)
      end
    end
  end

  describe '#mp_with_score' do
    it 'returns number of main match players with score' do
      expect(lineup_team_score_seven.mp_with_score).to eq(11)
    end
  end

  describe '#opponent' do
    context 'when lineup of host team' do
      it 'returns guest team' do
        opponent = lineup.match.guest
        create(:lineup, tour: lineup.tour, team: opponent)

        expect(lineup.opponent).to eq(opponent)
      end
    end

    context 'when lineup of guest team' do
      it 'returns host team' do
        match = create(:match, guest: lineup_team.team, tour: lineup_team.tour)
        create(:lineup, tour: lineup_team.tour, team: match.host)

        expect(lineup_team.opponent).to eq(match.host)
      end
    end
  end

  describe '#match_result' do
    context 'when lineup of host team' do
      it 'returns result' do
        match = create(:match, host: lineup_team_score_seven.team, tour: lineup_team_score_seven.tour)
        create(:lineup, :with_team_and_score_seven, tour: lineup_team_score_eight.tour, team: match.guest)

        expect(lineup_team_score_seven.match_result).to eq('1-0')
      end
    end

    context 'when lineup of guest team' do
      it 'returns result' do
        match = create(:match, guest: lineup_team_score_seven.team, tour: lineup_team_score_seven.tour)
        create(:lineup, :with_team_and_score_eight, tour: lineup_team_score_seven.tour, team: match.host)

        expect(lineup_team_score_seven.match_result).to eq('1-4')
      end
    end
  end

  describe '#players_count' do
    context 'when mantra tour' do
      it { expect(lineup.players_count).to eq(20) }
    end

    context 'when national tour' do
      let(:league) { create(:league, :fanta_league) }
      let(:tour) { create(:closed_tour, league: league, tournament_round: create(:tournament_round, tournament: league.tournament)) }
      let!(:lineup) { create(:lineup, tour: tour) }

      it { expect(lineup.players_count).to eq(16) }
    end
  end

  describe '#best_player' do
    context 'without match players' do
      it { expect(lineup.best_player).to be_nil }
    end

    context 'with match players without scores' do
      it 'returns player' do
        expect(lineup_team.best_player).not_to be_nil
      end
    end

    context 'with match players with scores' do
      let(:round_player) { lineup_team_score_five.match_players.main.first.round_player }

      before do
        round_player.update(final_score: 8)
      end

      it 'returns player' do
        expect(lineup_team_score_five.best_player).to eq(round_player.player)
      end
    end
  end

  describe '#average_bench' do
    context 'without match players' do
      it { expect(lineup.average_bench).to eq(0) }
    end

    context 'with match players without scores' do
      it 'returns player' do
        expect(lineup_team.average_bench).to eq(0)
      end
    end

    context 'with match players with scores on subs' do
      it 'returns player' do
        expect(lineup_team_score_five.average_bench).to eq(5.0)
      end
    end
  end

  describe '#best_main_score' do
    context 'without match players' do
      it { expect(lineup.best_main_score).to eq(0) }
    end

    context 'with main match players at equal scores' do
      it 'returns the score' do
        expect(lineup_team_score_five.best_main_score).to eq(5.0)
      end
    end

    context 'with main match players at varying scores' do
      before { lineup_team_score_five.match_players.main.last.round_player.update(score: 9.0) }

      it 'returns max score among main players' do
        expect(lineup_team_score_five.best_main_score).to eq(9.0)
      end
    end
  end

  describe '#best_bench_score' do
    context 'without match players' do
      it { expect(lineup.best_bench_score).to eq(0) }
    end

    context 'with bench match players at equal scores' do
      it 'returns the score' do
        expect(lineup_team_score_five.best_bench_score).to eq(5.0)
      end
    end

    context 'with bench match players at varying scores' do
      before { lineup_team_score_five.match_players.subs_bench.last.round_player.update(score: 9.0) }

      it 'returns max score among bench players' do
        expect(lineup_team_score_five.best_bench_score).to eq(9.0)
      end
    end
  end

  describe '#last_edited_at' do
    context 'when lineup is created' do
      it 'sets last_edited_at automatically' do
        lineup = create(:lineup)
        expect(lineup.last_edited_at).to be_present
      end

      it 'does not override explicitly provided last_edited_at' do
        time = 2.hours.ago
        lineup = create(:lineup, last_edited_at: time)
        expect(lineup.last_edited_at).to be_within(1.second).of(time)
      end
    end
  end

  describe '#fanta_copyable?' do # rubocop:disable RSpec/MultipleMemoizedHelpers
    let(:user) { create(:user) }
    let(:tournament) { create(:fanta_tournament) }
    let(:tournament_round) { create(:tournament_round, tournament: tournament) }
    let(:source_league) { create(:active_league, tournament: tournament) }
    let(:target_league) { create(:active_league, tournament: tournament) }
    let(:source_team) { create(:team, user: user, league: source_league) }
    let(:target_team) { create(:team, user: user, league: target_league) }
    let(:source_tour) { create(:set_lineup_tour, league: source_league, tournament_round: tournament_round) }
    let(:target_tour) { create(:set_lineup_tour, league: target_league, tournament_round: tournament_round) }
    let(:fanta_lineup) { create(:lineup, team: source_team, tour: source_tour) }

    before { target_team && target_tour }

    context 'when tour is fanta and other league has open tour without lineup' do # rubocop:disable RSpec/MultipleMemoizedHelpers
      it { expect(fanta_lineup.fanta_copyable?).to be(true) }
    end

    context 'when tour is not fanta' do # rubocop:disable RSpec/MultipleMemoizedHelpers
      let(:fanta_lineup) { create(:lineup) }

      it { expect(fanta_lineup.fanta_copyable?).to be(false) }
    end

    context 'when other league already has a lineup for this round' do # rubocop:disable RSpec/MultipleMemoizedHelpers
      before { create(:lineup, team: target_team, tour: target_tour) }

      it { expect(fanta_lineup.fanta_copyable?).to be(false) }
    end

    context 'when other league tour is not open' do # rubocop:disable RSpec/MultipleMemoizedHelpers
      let(:target_tour) { create(:closed_tour, league: target_league, tournament_round: tournament_round) }

      it { expect(fanta_lineup.fanta_copyable?).to be(false) }
    end

    context 'when user has no other teams in the same tournament' do # rubocop:disable RSpec/MultipleMemoizedHelpers
      let(:target_team) { nil }
      let(:target_tour) { nil }

      it { expect(fanta_lineup.fanta_copyable?).to be(false) }
    end
  end

  describe '#bench_total_score' do
    context 'without match players' do
      it { expect(lineup.bench_total_score).to eq(0) }
    end

    context 'with bench match players' do
      let(:fanta_lineup) { create(:lineup, :with_fanta_score_five) }

      it 'returns sum of bench player scores' do
        expect(fanta_lineup.bench_total_score).to eq(25.0)
      end
    end
  end

  describe '.ranked' do
    let(:tour) { create(:tour) }

    it 'orders by saved position ascending' do
      third = create(:lineup, tour: tour, position: 3)
      first = create(:lineup, tour: tour, position: 1)
      second = create(:lineup, tour: tour, position: 2)

      expect(tour.lineups.ranked).to eq([first, second, third])
    end

    it 'puts lineups without a position last, ordered by final_score desc' do
      ranked = create(:lineup, tour: tour, position: 1, final_score: 10)
      unscored = create(:lineup, tour: tour, position: nil, final_score: 5)
      higher = create(:lineup, tour: tour, position: nil, final_score: 40)

      expect(tour.lineups.ranked).to eq([ranked, higher, unscored])
    end
  end
end
