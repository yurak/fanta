RSpec.describe Scores::Injectors::FotmobMatch do
  let(:match) { create(:tournament_match, page_url: '/matches/inter-vs-arsenal/2tgrh0#4621502') }
  let(:injector) { described_class.new(match) }
  let(:finished_status) do
    { 'started' => true, 'finished' => true, 'awarded' => false, 'scoreStr' => '2 - 1' }
  end
  let(:match_data) do
    {
      'general' => { 'leagueRoundName' => match.tournament_round.number.to_s },
      'header' => { 'status' => finished_status },
      'content' => {}
    }
  end

  before do
    allow(injector).to receive(:match_data).and_return(match_data)
    allow(Scores::Injectors::FotmobPlayersData).to receive(:call).and_return({})
  end

  # FotMob reports a match stopped part way through as finished, carrying the score it had when
  # play was halted. Round 2653 took Rayo 0-0 Athletic as a real goalless draw because of it.
  describe '#call with an abandoned match' do
    let(:finished_status) do
      { 'started' => true, 'finished' => true, 'awarded' => false, 'cancelled' => true,
        'scoreStr' => '0 - 0',
        'reason' => { 'short' => 'Ab', 'shortKey' => 'aborted_short', 'long' => 'Abandoned',
                      'longKey' => 'aborted' } }
    end

    before do
      allow(Scores::Injectors::FotmobPlayersData).to receive(:call).and_return(
        { 123 => { rating: 7.5, played_minutes: 45 } }
      )
      injector.call
      match.reload
    end

    it 'writes no score' do
      expect(match.host_score).to be_nil
    end

    it 'leaves the match unplayed' do
      expect(match.status).to eq('scheduled')
    end

    # so the round is not counted as played and the tour cannot be closed before the replay
    it 'keeps the round short of finished' do
      expect(match.tournament_round.finished?).to be(false)
    end
  end

  describe '#call' do
    context 'when match is finished' do
      before do
        allow(Scores::Injectors::FotmobPlayersData).to receive(:call).and_return(
          { 123 => { rating: 7.5, played_minutes: 90 } }
        )
      end

      it 'updates host score' do
        injector.call
        expect(match.reload.host_score).to eq(2)
      end

      it 'updates guest score' do
        injector.call
        expect(match.reload.guest_score).to eq(1)
      end

      it 'records the missed players on the match' do
        allow(Scores::Injectors::FotmobPlayersData)
          .to receive(:call).and_return({ 123 => { rating: 7.5, played_minutes: 90 } })
        injector.call

        expect(match.reload.missed_players_data).to eq('123' => { 'rating' => 7.5, 'played_minutes' => 90 })
      end
    end

    context 'when match is finished but players data is not ready (all played_minutes are zero)' do
      before do
        players = {
          101 => { rating: 7.5, played_minutes: 0 },
          102 => { rating: 6.0, played_minutes: 0 }
        }
        allow(Scores::Injectors::FotmobPlayersData).to receive(:call).and_return(players)
      end

      it 'does not update scores' do
        injector.call
        expect(match.reload.host_score).to be_nil
      end

      it 'records no missed players' do
        injector.call
        expect(match.reload.missed_players_data).to be_nil
      end
    end

    context 'when match is not finished' do
      let(:finished_status) { { 'started' => true, 'finished' => false, 'awarded' => false } }

      it 'does not update scores' do
        injector.call
        expect(match.reload.host_score).to be_nil
      end
    end

    context 'when run_mode is :live and the match is in progress' do
      let(:injector) { described_class.new(match, run_mode: :live) }
      let(:finished_status) do
        { 'started' => true, 'finished' => false, 'awarded' => false, 'scoreStr' => '1 - 0',
          'liveTime' => { 'short' => "30'" } }
      end

      before do
        # FotMob withholds played_minutes during a live match (0 for everyone) but streams ratings
        allow(Scores::Injectors::FotmobPlayersData).to receive(:call).and_return({ 123 => { rating: 7.2, played_minutes: 0 } })
      end

      it 'updates the live score' do
        injector.call
        expect(match.reload.host_score).to eq(1)
      end

      it 'marks the match as live' do
        injector.call
        expect(match.reload).to be_live
      end

      it 'stores the live minute' do
        injector.call
        expect(match.reload.live_minute).to eq(30)
      end

      it 'does not run the missed-players audit while in progress' do
        injector.call
        expect(match.reload.missed_players_data).to be_nil
      end
    end

    context 'when run_mode is :live, in progress, but no ratings are available yet' do
      let(:injector) { described_class.new(match, run_mode: :live) }
      let(:finished_status) do
        { 'started' => true, 'finished' => false, 'awarded' => false, 'scoreStr' => '1 - 0',
          'liveTime' => { 'short' => "5'" } }
      end

      before do
        # early minutes: FotMob has a scoreline but no ratings yet
        allow(Scores::Injectors::FotmobPlayersData).to receive(:call).and_return({ 123 => { rating: 0, played_minutes: 0 } })
      end

      it 'still writes the provisional live score' do
        injector.call
        expect(match.reload.host_score).to eq(1)
      end

      it 'marks the match as live' do
        injector.call
        expect(match.reload).to be_live
      end

      it 'stores the live minute' do
        injector.call
        expect(match.reload.live_minute).to eq(5)
      end

      it 'does not run the audit' do
        injector.call
        expect(match.reload.missed_players_data).to be_nil
      end
    end

    context 'when run_mode is :live and the match is finished' do
      let(:injector) { described_class.new(match, run_mode: :live) }

      before do
        allow(Scores::Injectors::FotmobPlayersData).to receive(:call).and_return({ 123 => { rating: 7.5, played_minutes: 90 } })
      end

      it 'marks the match as finished' do
        injector.call
        expect(match.reload).to be_finished
      end

      it 'clears the live minute at full time' do
        match.update!(live_minute: 45)
        injector.call
        expect(match.reload.live_minute).to be_nil
      end

      it 'runs the missed-players audit at full time' do
        injector.call
        expect(match.reload.missed_players_data).not_to be_nil
      end

      # the pass that first sees full time is the only one live_inject will ever run on this match:
      # afterwards the match is `finished` and drops out of the live scope, so it has to write
      # everything now instead of leaving zeros for the moderated pass hours later
      context 'with a round player of the home club' do
        let(:finished_status) do
          { 'started' => true, 'finished' => true, 'awarded' => false, 'scoreStr' => '2 - 0' }
        end
        let(:player) { create(:player, :with_pos_dc, fotmob_id: 123, club: match.host_club) }
        let!(:round_player) { create(:round_player, player: player, tournament_round: match.tournament_round) }

        before { injector.call }

        it 'stores the real played minutes instead of the live placeholder' do
          expect(round_player.reload.played_minutes).to eq(90)
        end

        it 'awards the cleansheet the live pass had to defer' do
          expect(round_player.reload.cleansheet).to be(true)
        end
      end
    end

    context 'when run_mode is :live and the match is finished without published stats' do
      let(:injector) { described_class.new(match, run_mode: :live) }
      let(:player) { create(:player, :with_pos_dc, fotmob_id: 123, club: match.host_club) }
      let!(:round_player) { create(:round_player, player: player, tournament_round: match.tournament_round) }

      before do
        # FotMob calls it full time but has not published the minutes yet
        allow(Scores::Injectors::FotmobPlayersData).to receive(:call).and_return({ 123 => { rating: 7.5, played_minutes: 0 } })
        injector.call
      end

      it 'leaves the match live so the next pass picks it up again' do
        expect(match.reload).not_to be_finished
      end

      it 'writes no half-finished row' do
        expect(round_player.reload.played_minutes).to eq(0)
      end

      it 'awards no cleansheet on missing data' do
        expect(round_player.reload.cleansheet).to be(false)
      end
    end

    context 'when run_mode is :schedule' do
      let(:injector) { described_class.new(match, run_mode: :schedule) }
      let(:finished_status) do
        { 'started' => false, 'finished' => false, 'utcTime' => '2027-01-16T14:30:00.000Z', 'matchDateTbd' => false }
      end

      it 'refreshes the kickoff date' do
        injector.call
        expect(match.reload.date).to eq('JAN 16, 2027')
      end

      it 'refreshes the kickoff time' do
        injector.call
        expect(match.reload.time).to eq('14:30')
      end

      it 'does not write scores' do
        injector.call
        expect(match.reload.host_score).to be_nil
      end

      it 'does not run the audit' do
        injector.call
        expect(match.reload.missed_players_data).to be_nil
      end

      context 'when the kickoff time is still TBD' do
        let(:finished_status) do
          { 'started' => false, 'finished' => false, 'utcTime' => '2027-01-16T14:30:00.000Z', 'matchDateTbd' => true }
        end

        it 'leaves the stored date untouched' do
          match.update!(date: 'OLD', time: '00:00')
          injector.call
          expect(match.reload.date).to eq('OLD')
        end
      end
    end

    context 'when fetched data belongs to a different round (e.g. Cup instead of league)' do
      let(:match_data) do
        {
          'general' => { 'leagueRoundName' => (match.tournament_round.number + 1).to_s },
          'header' => { 'status' => finished_status },
          'content' => {}
        }
      end

      it 'does not update scores' do
        injector.call
        expect(match.reload.host_score).to be_nil
      end
    end

    context 'when tournament has skip_round_check enabled' do
      let(:wrong_round_data) do
        {
          'general' => { 'leagueRoundName' => 'Regular Season' },
          'header' => { 'status' => finished_status },
          'content' => {}
        }
      end

      before do
        match.tournament_round.tournament.update!(skip_round_check: true)
        allow(injector).to receive(:match_data).and_return(wrong_round_data)
        allow(Scores::Injectors::FotmobPlayersData).to receive(:call).and_return(
          { 123 => { rating: 7.5, played_minutes: 90 } }
        )
      end

      it 'updates host score' do
        injector.call
        expect(match.reload.host_score).to eq(2)
      end

      it 'updates guest score' do
        injector.call
        expect(match.reload.guest_score).to eq(1)
      end
    end
  end

  describe '#call storing absences' do
    let(:run_mode) { :schedule }
    let(:finished_status) { { 'started' => false, 'finished' => false } }
    let(:injector) { described_class.new(match, run_mode: run_mode) }
    let!(:player) { create(:player, club: match.host_club, fotmob_id: 123) }
    let(:match_data) do
      {
        'general' => { 'leagueRoundName' => round_name },
        'header' => { 'status' => finished_status },
        'content' => {
          'lineup' => {
            'homeTeam' => { 'id' => 1, 'unavailable' => [{ 'id' => 123, 'unavailability' => { 'type' => 'injury' } }] },
            'awayTeam' => { 'id' => 2 }
          }
        }
      }
    end
    let(:round_name) { match.tournament_round.number.to_s }

    before { injector.call }

    context 'when run_mode is :schedule' do
      it 'stores the absence' do
        expect(player.reload.player_absence).to be_injury
      end
    end

    context 'when the match has started' do
      let(:finished_status) { { 'started' => true, 'finished' => false, 'scoreStr' => '0 - 0' } }

      it 'stores nothing' do
        expect(player.reload.player_absence).to be_nil
      end
    end

    context 'with a national tournament' do
      let(:match) do
        tournament = create(:tournament, :with_national_teams)
        create(:national_match, page_url: '/matches/x/1#2',
                                tournament_round: create(:tournament_round, tournament: tournament),
                                host_team: tournament.national_teams.first,
                                guest_team: tournament.national_teams.second)
      end
      let!(:player) { create(:player, fotmob_id: 123) }

      it 'stores nothing' do
        expect(player.reload.player_absence).to be_nil
      end
    end

    context 'when the fetched data belongs to a different round' do
      let(:round_name) { (match.tournament_round.number + 1).to_s }

      it 'stores nothing' do
        expect(player.reload.player_absence).to be_nil
      end
    end

    context 'when run_mode is :live' do
      let(:run_mode) { :live }

      it 'stores nothing' do
        expect(player.reload.player_absence).to be_nil
      end
    end

    context 'when run_mode is :final' do
      let(:run_mode) { :final }

      it 'stores nothing' do
        expect(player.reload.player_absence).to be_nil
      end
    end
  end

  describe '#correct_round?' do
    subject { injector.send(:correct_round?) }

    context 'when fetched round matches tournament round number' do
      it { is_expected.to be true }
    end

    context 'when fetched round does not match' do
      let(:match_data) do
        {
          'general' => { 'leagueRoundName' => (match.tournament_round.number + 5).to_s },
          'header' => { 'status' => finished_status },
          'content' => {}
        }
      end

      it { is_expected.to be false }
    end

    context 'when leagueRoundName is missing from match_data' do
      let(:match_data) { { 'header' => { 'status' => finished_status }, 'content' => {} } }

      it { is_expected.to be false }
    end

    context 'when tournament has skip_round_check enabled' do
      before { match.tournament_round.tournament.update!(skip_round_check: true) }

      it { is_expected.to be true }
    end
  end

  describe '#match_finished?' do
    subject { injector.send(:match_finished?) }

    context 'when started and finished' do
      it { is_expected.to be true }
    end

    context 'when awarded and finished' do
      let(:finished_status) { { 'started' => false, 'awarded' => true, 'finished' => true, 'scoreStr' => '3 - 0' } }

      it { is_expected.to be true }
    end

    context 'when started but not finished' do
      let(:finished_status) { { 'started' => true, 'finished' => false, 'awarded' => false } }

      it { is_expected.to be false }
    end

    context 'when neither started nor awarded' do
      let(:finished_status) { { 'started' => false, 'awarded' => false, 'finished' => false } }

      it { is_expected.to be_falsy }
    end

    context 'when header is missing from match_data' do
      let(:match_data) { {} }

      it { is_expected.to be_falsy }
    end
  end

  describe '#players_data_ready?' do
    subject { injector.send(:players_data_ready?) }

    context 'when at least one player has played_minutes > 0' do
      before do
        allow(Scores::Injectors::FotmobPlayersData).to receive(:call).and_return(
          { 101 => { rating: 7.5, played_minutes: 90 },
            102 => { rating: 6.0, played_minutes: 0 } }
        )
      end

      it { is_expected.to be true }
    end

    context 'when all players have played_minutes = 0' do
      before do
        allow(Scores::Injectors::FotmobPlayersData).to receive(:call).and_return(
          { 101 => { rating: 7.5, played_minutes: 0 },
            102 => { rating: 6.0, played_minutes: 0 } }
        )
      end

      it { is_expected.to be false }
    end

    context 'when players_hash is empty' do
      before do
        allow(Scores::Injectors::FotmobPlayersData).to receive(:call).and_return({})
      end

      it { is_expected.to be false }
    end

    context 'when run_mode is :live' do
      let(:injector) { described_class.new(match, run_mode: :live) }

      context 'when a player has a rating but no minutes yet (live match)' do
        let(:finished_status) do
          { 'started' => true, 'finished' => false, 'awarded' => false, 'scoreStr' => '1 - 0' }
        end

        before do
          allow(Scores::Injectors::FotmobPlayersData).to receive(:call).and_return(
            { 101 => { rating: 7.2, played_minutes: 0 } }
          )
        end

        it { is_expected.to be true }
      end

      context 'when no player has a positive rating' do
        before do
          allow(Scores::Injectors::FotmobPlayersData).to receive(:call).and_return(
            { 101 => { rating: 0, played_minutes: 0 } }
          )
        end

        it { is_expected.to be false }
      end
    end
  end

  describe '#players_hash' do
    it 'returns the result of FotmobPlayersData' do
      players = { 99 => { rating: 8.0 } }
      allow(Scores::Injectors::FotmobPlayersData).to receive(:call).and_return(players)
      expect(injector.send(:players_hash)).to eq(players)
    end
  end

  describe '#host_result and #guest_result' do
    it 'parses host score from scoreStr' do
      expect(injector.send(:host_result)).to eq('2')
    end

    it 'parses guest score from scoreStr' do
      expect(injector.send(:guest_result)).to eq('1')
    end
  end

  describe '#missed_penalty' do
    subject(:result) { injector.send(:missed_penalty, round_player, player_data, penalty_minutes) }

    let(:round_player) { create(:round_player, :with_pos_por) }
    let(:player_data) { { missed_goals: 1 } }
    let(:penalty_minutes) { [55] }

    it 'counts a penalty conceded while the keeper was on the pitch' do
      expect(result).to eq(1)
    end

    context 'when the keeper came on after the penalty' do
      let(:player_data) { { missed_goals: 1, sub_in_minute: 70 } }

      it { is_expected.to eq(0) }
    end

    context 'when the keeper went off before the penalty' do
      let(:player_data) { { missed_goals: 1, sub_out_minute: 40 } }

      it { is_expected.to eq(0) }
    end

    context 'when the player is not a keeper' do
      let(:round_player) { create(:round_player, :with_pos_dc) }

      it { is_expected.to eq(0) }
    end

    context 'when FotMob reports the stat directly' do
      let(:player_data) { { penalty_missed_goals: 2 } }
      let(:penalty_minutes) { [] }

      it { is_expected.to eq(2) }
    end

    context 'when the keeper conceded nothing (sent off before the penalty)' do
      let(:player_data) { { missed_goals: 0 } }

      it { is_expected.to eq(0) }
    end

    context 'with more penalties in the window than goals conceded' do
      let(:player_data) { { missed_goals: 1 } }
      let(:penalty_minutes) { [30, 60] }

      it 'never reports more than he actually conceded' do
        expect(result).to eq(1)
      end
    end

    context 'without penalties in the match' do
      let(:penalty_minutes) { [] }

      it { is_expected.to eq(0) }
    end
  end

  describe '#full_player_hash penalty split for a keeper' do
    subject(:hash) { injector.send(:full_player_hash, round_player, player_data, conceded) }

    let(:round_player) { create(:round_player, :with_pos_por) }
    let(:player_data) { { rating: 6.0, played_minutes: 90, missed_goals: 3, conceded_penalty: 1 } }
    let(:conceded) { { total: 3, minutes: [10, 40, 88], penalty_minutes: [88] } }

    it 'records the penalty goal as missed_penalty' do
      expect(hash[:missed_penalty]).to eq(1)
    end

    it 'drops the penalty goal from missed_goals' do
      expect(hash[:missed_goals]).to eq(2)
    end

    it 'keeps conceded_penalty as the foul stat' do
      expect(hash[:conceded_penalty]).to eq(1)
    end

    context 'without penalties among the conceded goals' do
      let(:conceded) { { total: 3, minutes: [10, 40, 88], penalty_minutes: [] } }

      it 'leaves missed_goals untouched' do
        expect(hash[:missed_goals]).to eq(3)
      end

      it 'records no missed_penalty' do
        expect(hash[:missed_penalty]).to eq(0)
      end
    end
  end

  describe '#full_player_hash' do
    subject(:hash) { injector.send(:full_player_hash, round_player, player_data, conceded) }

    let(:conceded) { { total: 0, minutes: [], penalty_minutes: [] } }

    let(:round_player) { create(:round_player, :with_pos_dc) }
    let(:player_data) do
      {
        rating: 7.5, played_minutes: 90, goals: 1, assists: 0,
        scored_penalty: 0, caught_penalty: 0, failed_penalty: 0,
        missed_goals: 0, own_goals: 0, saves: 0,
        yellow_card: nil, red_card: nil, conceded_penalty: 0, penalties_won: 0
      }
    end

    it { expect(hash).to include(score: 7.5, goals: 1, assists: 0, played_minutes: 90) }

    it 'includes cleansheet for defender with no goals conceded' do
      expect(hash[:cleansheet]).to be true
    end

    it 'includes conceded_penalty key' do
      expect(hash).to have_key(:conceded_penalty)
    end

    it 'marks player as in_squad' do
      expect(hash[:in_squad]).to be true
    end

    context 'when the match is still being played' do
      let(:injector) { described_class.new(match, run_mode: :live) }
      let(:finished_status) do
        { 'started' => true, 'finished' => false, 'awarded' => false, 'scoreStr' => '1 - 0' }
      end

      it 'forces played_minutes to 0' do
        expect(hash[:played_minutes]).to eq(0)
      end

      it 'defers the cleansheet (minutes below the threshold)' do
        expect(hash[:cleansheet]).to be false
      end
    end
  end

  describe '#full_player_hash cleansheet timing for a subbed-off defender' do
    subject(:cleansheet) do
      injector.send(:full_player_hash, round_player, player_data,
                    { total: 1, minutes: conceded_minutes, penalty_minutes: [] })[:cleansheet]
    end

    let(:round_player) { create(:round_player, :with_pos_dc) }
    let(:player_data) { { rating: 7.0, played_minutes: 70, sub_out_minute: 70, goals: 0, assists: 0 } }
    let(:conceded_minutes) { [75] }

    it 'awards the cleansheet when the goal fell after he left the pitch' do
      expect(cleansheet).to be true
    end

    context 'when the goal was conceded while he was on the pitch' do
      let(:conceded_minutes) { [65] }

      it 'does not award the cleansheet' do
        expect(cleansheet).to be false
      end
    end
  end

  describe '#goal_minutes_conceded_by' do
    let(:match_data) do
      {
        'general' => { 'leagueRoundName' => match.tournament_round.number.to_s },
        'header' => { 'status' => finished_status },
        'content' => { 'matchFacts' => { 'events' => { 'events' => events } } }
      }
    end
    let(:events) do
      [
        { 'type' => 'Goal', 'time' => 20, 'overloadTime' => nil, 'isHome' => true, 'isPenaltyShootoutEvent' => false },
        { 'type' => 'Goal', 'time' => 90, 'overloadTime' => 3, 'isHome' => false, 'isPenaltyShootoutEvent' => false },
        { 'type' => 'Goal', 'time' => 50, 'isHome' => false, 'isPenaltyShootoutEvent' => true },
        { 'type' => 'Substitution', 'time' => 70, 'overloadTime' => 0, 'isHome' => true }
      ]
    end

    it 'collects the minutes the host conceded (goals scored by the guest)' do
      expect(injector.send(:goal_minutes_conceded_by, home: true)).to eq([93])
    end

    it 'collects the minutes the guest conceded (goals scored by the host)' do
      expect(injector.send(:goal_minutes_conceded_by, home: false)).to eq([20])
    end

    it 'ignores penalty shootout goals' do
      expect(injector.send(:goal_minutes_conceded_by, home: true)).not_to include(50)
    end
  end

  describe '#update_round_player' do
    let(:player) { create(:player, fotmob_id: 99_001) }
    let(:round_player) { create(:round_player, player: player, tournament_round: match.tournament_round) }

    before do
      allow(Scores::Injectors::FotmobPlayersData).to receive(:call).and_return(
        { 99_001 => { rating: 7.5, played_minutes: 90 } }
      )
    end

    context 'when player is in the hash' do
      it 'updates round_player' do
        expect do
          injector.send(:update_round_player, round_player, { total: 0, minutes: [], penalty_minutes: [] })
        end.to(change { round_player.reload.updated_at })
      end

      it 'marks player as in_squad' do
        injector.send(:update_round_player, round_player, { total: 0, minutes: [], penalty_minutes: [] })
        expect(round_player.reload.in_squad).to be true
      end

      it 'removes player from hash to prevent duplicate processing' do
        injector.send(:update_round_player, round_player, { total: 0, minutes: [], penalty_minutes: [] })
        expect(injector.send(:players_hash)).not_to have_key(99_001)
      end
    end

    context 'when player is not in the hash' do
      before do
        allow(Scores::Injectors::FotmobPlayersData).to receive(:call).and_return({})
      end

      it 'does nothing' do
        expect do
          injector.send(:update_round_player, round_player, { total: 0, minutes: [], penalty_minutes: [] })
        end.not_to(change { round_player.reload.score })
      end
    end
  end

  # RoundPlayers::Creator builds the round's rows from the squad as it stood when it ran, so anyone
  # linked to his club or national team afterwards has nowhere for the score to land — and the sides
  # the injector walks are scoped by the very link he is missing.
  describe 'a rated player the round has no row for' do
    let(:club) { match.host_club }
    let!(:latecomer) { create(:player, club: club, fotmob_id: 777) }

    let(:match_data) do
      {
        'general' => { 'leagueRoundName' => match.tournament_round.number.to_s },
        'header' => { 'status' => finished_status },
        'content' => {
          'lineup' => {
            'lineupType' => 'standard',
            'homeTeam' => { 'starters' => [{ 'id' => 777 }], 'subs' => [] },
            'awayTeam' => { 'starters' => [], 'subs' => [] }
          }
        }
      }
    end

    before do
      allow(Scores::Injectors::FotmobPlayersData).to receive(:call).and_return(
        { 777 => { fotmob_id: 777, source_name: 'late comer', rating: 7.2, played_minutes: 90 } }
      )
    end

    it 'builds the row the score needs' do
      expect { injector.call }.to change { RoundPlayer.where(tournament_round: match.tournament_round, player: latecomer).count }
        .from(0).to(1)
    end

    it 'scores him' do
      injector.call

      expect(RoundPlayer.find_by(tournament_round: match.tournament_round, player: latecomer).score).to eq(7.2)
    end

    it 'keeps him out of the missed list' do
      injector.call

      expect(match.reload.missed_players_data).to eq({})
    end

    it 'leaves a player we do not carry in the missed list' do
      latecomer.destroy

      injector.call

      expect(match.reload.missed_players_data.keys).to eq(['777'])
    end

    # our club data disagreeing with the source is not a late arrival: either we missed his
    # transfer or the id is wrong, and both deserve a look rather than a score
    it 'leaves a player we hold at another club in the missed list' do
      latecomer.update!(club: create(:club))

      injector.call

      expect(match.reload.missed_players_data.keys).to eq(['777'])
    end

    it 'builds no row for him' do
      latecomer.update!(club: create(:club))

      expect { injector.call }.not_to(change { RoundPlayer.where(player: latecomer).count })
    end

    context 'with a national match' do
      let(:club) { create(:club) } # his club says nothing here: no club plays a national round
      let(:match) do
        tournament = create(:tournament, :with_national_teams)
        create(:national_match, page_url: '/matches/x/1#2',
                                tournament_round: create(:tournament_round, tournament: tournament),
                                host_team: tournament.national_teams.first,
                                guest_team: tournament.national_teams.second)
      end
      let(:round) { match.tournament_round }

      it 'adopts a player carrying no national team' do
        latecomer.update!(national_team: nil)

        expect { injector.call }
          .to change { RoundPlayer.where(tournament_round: round, player: latecomer).count }.from(0).to(1)
      end

      it 'adopts a player of the side he is listed under' do
        latecomer.update!(national_team: match.host_team)

        expect { injector.call }
          .to change { RoundPlayer.where(tournament_round: round, player: latecomer).count }.from(0).to(1)
      end

      it 'leaves a player tied to another national team alone' do
        latecomer.update!(national_team: create(:national_team))

        expect { injector.call }.not_to(change { RoundPlayer.where(player: latecomer).count })
      end
    end

    # a predicted lineup is a tipster's guess, so it says nothing about who actually played
    it 'builds nothing from an unconfirmed team sheet' do
      match_data['content']['lineup']['lineupType'] = 'predicted'

      expect { injector.call }.not_to(change { RoundPlayer.where(player: latecomer).count })
    end
  end

  # FotMob publishes player stats only once it starts rating people, a quarter of an hour in, but the
  # match is marked live long before that — so every player of it was shown as "not in squad" while
  # they were on the pitch. The lineup is there from the team sheet, so it answers that question.
  describe 'marking the squad before the first ratings' do
    let(:live_injector) { described_class.new(match, run_mode: :live) }
    let!(:starter) { squad_member(101) }
    let!(:benched) { squad_member(202) }

    def squad_member(fotmob_id)
      create(:round_player, tournament_round: match.tournament_round, in_squad: false,
                            player: create(:player, fotmob_id: fotmob_id))
    end

    def lineup_data(type)
      {
        'general' => { 'leagueRoundName' => match.tournament_round.number.to_s },
        'header' => { 'status' => { 'started' => true, 'finished' => false, 'scoreStr' => '0 - 0' } },
        'content' => {
          'lineup' => {
            'lineupType' => type,
            'homeTeam' => { 'starters' => [{ 'id' => starter.player.fotmob_id }], 'subs' => [] },
            'awayTeam' => { 'starters' => [], 'subs' => [{ 'id' => benched.player.fotmob_id }] }
          }
        }
      }
    end

    before do
      allow(live_injector).to receive(:match_data).and_return(lineup_data('standard'))
      allow(Scores::Injectors::FotmobPlayersData).to receive(:call).and_return({})
    end

    it 'marks a starter as being in the squad' do
      expect { live_injector.call }.to change { starter.reload.in_squad }.from(false).to(true)
    end

    # Being on the bench is still being in the squad — he may yet come on.
    it 'marks a substitute as being in the squad' do
      expect { live_injector.call }.to change { benched.reload.in_squad }.from(false).to(true)
    end

    it 'leaves a player who is in neither list alone' do
      elsewhere = squad_member(303)

      expect { live_injector.call }.not_to(change { elsewhere.reload.in_squad })
    end

    it 'writes no score' do
      expect { live_injector.call }.not_to(change { starter.reload.score })
    end

    # Our own player without a FotMob id and a lineup entry without one both collapse to 0, which
    # would otherwise put a stranger in the squad.
    it 'does not match a player who has no FotMob id' do
      unknown = create(:round_player, tournament_round: match.tournament_round, in_squad: false,
                                      player: create(:player, fotmob_id: nil))

      expect { live_injector.call }.not_to(change { unknown.reload.in_squad })
    end

    # A tipping provider's guess, and the previous round's eleven, are not this match's squad.
    %w[predicted lastStarting11].each do |type|
      it "ignores a #{type} lineup" do
        allow(live_injector).to receive(:match_data).and_return(lineup_data(type))

        expect { live_injector.call }.not_to(change { starter.reload.in_squad })
      end
    end
  end

  describe 'scrape resilience' do
    # a fresh instance whose #match_data is NOT stubbed, so the real fetch path runs
    let(:live_injector) { described_class.new(match) }

    it 'returns {} when FotMob blocks the request' do
      allow(RestClient::Request).to receive(:execute).and_raise(RestClient::Forbidden)

      expect(live_injector.send(:match_data)).to eq({})
    end

    it 'returns {} when the page has no parseable data' do
      allow(RestClient::Request).to receive(:execute).and_return('<html>blocked</html>')

      expect(live_injector.send(:match_data)).to eq({})
    end

    it 'keeps the stored score instead of blanking it on a block' do
      match.update!(host_score: 2, guest_score: 1)
      allow(RestClient::Request).to receive(:execute).and_raise(RestClient::Forbidden)

      live_injector.call

      expect(match.reload.host_score).to eq(2)
    end
  end

  # The slug addresses the PAIRING, so once the teams meet again it serves that newer game instead
  # — which is how a league fixture came back as a cup tie. The match id addresses the match.
  describe 'which address it reads' do
    subject(:addressed_injector) { described_class.new(match) }

    let(:page) { '<html><script id="__NEXT_DATA__">{"props":{"pageProps":{"general":{}}}}</script></html>' }

    def urls_requested
      requested = []
      allow(RestClient::Request).to receive(:execute) do |args|
        requested << args[:url]
        page
      end
      addressed_injector.send(:match_data)
      requested
    end

    context 'with a source_match_id' do
      before { match.update!(source_match_id: '5837092') }

      it 'asks for the match by id' do
        expect(urls_requested).to eq(['https://www.fotmob.com/match/5837092'])
      end

      it 'never falls back to the slug once the id answers' do
        expect(urls_requested).to have_attributes(size: 1)
      end

      # a redirect on the id form must not overwrite the slug we are keeping as the fallback
      it 'leaves the stored page_url alone' do
        stored = match.page_url
        urls_requested

        expect(match.reload.page_url).to eq(stored)
      end
    end

    context 'when the id is not on file' do
      # the column is NOT NULL, so an unknown id reaches us as an empty string
      before { match.update!(source_match_id: '') }

      it 'falls back to the stored slug' do
        expect(urls_requested).to eq(["https://www.fotmob.com#{match.page_url}"])
      end
    end

    context 'when the id address fails' do
      let(:requested) { [] }

      before do
        match.update!(source_match_id: '5837092')
        allow(RestClient::Request).to receive(:execute) do |args|
          requested << args[:url]
          raise RestClient::ResourceNotFound if requested.size == 1

          page
        end
      end

      it 'still reads the match through the slug' do
        addressed_injector.send(:match_data)

        expect(requested.last).to eq("https://www.fotmob.com#{match.page_url}")
      end

      it 'does not report a scrape failure it recovered from' do
        addressed_injector.send(:match_data)

        expect(addressed_injector.scrape_health_failure?).to be(false)
      end
    end

    context 'when the id fails and there is no slug to fall back on' do
      before do
        match.update!(source_match_id: '5837092', page_url: '')
        allow(RestClient::Request).to receive(:execute).and_raise(RestClient::ResourceNotFound)
      end

      it 'reports the miss rather than swallowing it' do
        addressed_injector.send(:match_data)

        expect(addressed_injector.send(:instance_variable_get, :@scrape_failure)).to eq(:not_found)
      end
    end
  end

  # FotMob answers 308 whenever it renames a club in a slug — "new-york-red-bulls" became
  # "red-bull-new-york" — and rest-client raises on 308 instead of following it. Unfollowed, the
  # match silently stopped being scraped: no score, no status change, not even a missed-players line.
  describe 'a moved page' do
    subject(:moved_injector) { described_class.new(match) }

    let(:new_path) { '/matches/red-bull-new-york-vs-los-angeles-fc/4vdlmar7' }
    let(:redirect) do
      response = instance_double(RestClient::Response, code: 308, headers: { location: new_path })
      RestClient::PermanentRedirect.new(response)
    end

    before { match.update!(page_url: '/matches/new-york-red-bulls-vs-los-angeles-fc/4vdlmar7#5071345') }

    def stub_redirect_then(html)
      calls = 0
      allow(RestClient::Request).to receive(:execute) do
        calls += 1
        raise redirect if calls == 1

        html
      end
    end

    it 'follows the redirect and reads the page' do
      stub_redirect_then('<html><script id="__NEXT_DATA__">{"props":{"pageProps":{"general":{}}}}</script></html>')

      expect(moved_injector.send(:match_data)).to eq('general' => {})
    end

    it 'stores the new address so the next pass goes straight there' do
      stub_redirect_then('<html><script id="__NEXT_DATA__">{"props":{"pageProps":{}}}</script></html>')
      moved_injector.send(:match_data)

      expect(match.reload.page_url).to eq("#{new_path}#5071345")
    end

    it 'gives up when the redirect carries no location' do
      response = instance_double(RestClient::Response, code: 308, headers: {})
      allow(RestClient::Request).to receive(:execute).and_raise(RestClient::PermanentRedirect.new(response))

      expect(moved_injector.send(:match_data)).to eq({})
    end

    # One hop only: a site that redirects in a circle must not spin the injector.
    it 'does not chase a redirect loop' do
      allow(RestClient::Request).to receive(:execute).and_raise(redirect)

      moved_injector.send(:match_data)

      expect(RestClient::Request).to have_received(:execute).twice
    end
  end

  describe 'retry budget' do
    let(:sleeper) { class_double(Kernel, sleep: nil) }
    let(:budget) { Scores::ScrapeBudget.new(limit: 30, sleeper: sleeper) }
    let(:budget_injector) { described_class.new(match, budget: budget) }

    before do
      allow(RestClient::Request).to receive(:execute).and_raise(RestClient::InternalServerError.new(nil, 500))
    end

    it 'retries a 5xx while the budget lasts' do
      budget_injector.send(:match_data)

      expect(RestClient::Request).to have_received(:execute).exactly(3).times
    end

    it 'spends the budget on the backoff' do
      budget_injector.send(:match_data)

      expect(budget.spent).to eq(15)
    end

    context 'when the budget is already spent' do
      before { budget.take(30) }

      it 'gives up after the first attempt' do
        budget_injector.send(:match_data)

        expect(RestClient::Request).to have_received(:execute).once
      end

      it 'still reports a health failure' do
        budget_injector.send(:match_data)

        expect(budget_injector).to be_scrape_health_failure
      end
    end

    context 'with a non-retriable response' do
      before { allow(RestClient::Request).to receive(:execute).and_raise(RestClient::Forbidden) }

      it 'does not spend the budget' do
        budget_injector.send(:match_data)

        expect(budget.spent).to eq(0)
      end
    end
  end

  describe '#scrape_health_failure?' do
    let(:live_injector) { described_class.new(match) }

    it 'is true when FotMob blocks the request (403)' do
      allow(RestClient::Request).to receive(:execute).and_raise(RestClient::Forbidden)
      live_injector.send(:match_data)

      expect(live_injector.scrape_health_failure?).to be true
    end

    it 'is true when the page has no parseable data' do
      allow(RestClient::Request).to receive(:execute).and_return('<html>blocked</html>')
      live_injector.send(:match_data)

      expect(live_injector.scrape_health_failure?).to be true
    end

    it 'is false for a stale page_url (404)' do
      allow(RestClient::Request).to receive(:execute).and_raise(RestClient::ResourceNotFound)
      live_injector.send(:match_data)

      expect(live_injector.scrape_health_failure?).to be false
    end

    it 'is false when the page was fetched successfully' do
      allow(live_injector).to receive(:match_data).and_return({ 'header' => {} })

      expect(live_injector.scrape_health_failure?).to be false
    end
  end
end
