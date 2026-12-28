RSpec.describe Team do
  subject(:team) { create(:team) }

  describe 'Associations' do
    it { is_expected.to belong_to(:league).optional }
    it { is_expected.to belong_to(:user).optional }
    it { is_expected.to belong_to(:tournament).optional }
    it { is_expected.to have_many(:auction_bids).dependent(:destroy) }
    it { is_expected.to have_many(:player_teams).dependent(:destroy) }
    it { is_expected.to have_many(:players).through(:player_teams) }
    it { is_expected.to have_many(:lineups).order(tour_id: :desc).dependent(:destroy).inverse_of(:team) }
    it { is_expected.to have_many(:results).dependent(:destroy) }
    it { is_expected.to have_many(:transfers).dependent(:destroy) }

    it {
      expect(team).to have_many(:host_matches).class_name('Match').with_foreign_key('host_id')
                                              .dependent(:destroy).inverse_of(:host)
    }

    it {
      expect(team).to have_many(:guest_matches).class_name('Match').with_foreign_key('guest_id')
                                               .dependent(:destroy).inverse_of(:guest)
    }
  end

  describe 'Validations' do
    it { is_expected.to validate_presence_of :name }
    it { is_expected.to validate_length_of(:name).is_at_least(2).is_at_most(24) }
    it { is_expected.to validate_presence_of :code }
    it { is_expected.to validate_length_of(:code).is_at_least(2).is_at_most(3) }
    it { is_expected.to validate_length_of(:human_name).is_at_least(2).is_at_most(24) }
  end

  describe '#tournament' do
    context 'when tournament_id is set directly' do
      let(:tournament) { create(:tournament) }
      let(:team) { create(:team, tournament: tournament, league: nil) }

      it 'returns the direct tournament' do
        expect(team.tournament).to eq(tournament)
      end
    end

    context 'when tournament_id is nil but team has a league' do
      it 'returns the league tournament' do
        expect(team.tournament).to eq(team.league.tournament)
      end
    end

    context 'when neither tournament_id nor league is set' do
      let(:team) { create(:team, tournament: nil, league: nil) }

      it 'returns nil' do
        expect(team.tournament).to be_nil
      end
    end
  end

  describe '.by_tournament' do
    let(:tournament) { create(:tournament) }
    let!(:matching_team) { create(:team, tournament: tournament, league: nil) }
    let!(:other_team) { create(:team) }

    it 'includes teams with matching tournament_id' do
      expect(described_class.by_tournament(tournament.id)).to include(matching_team)
    end

    it 'excludes teams with different tournament_id' do
      expect(described_class.by_tournament(tournament.id)).not_to include(other_team)
    end
  end

  describe '.generate_name' do
    let(:tournament) { create(:tournament, slug_suffix: 'ua') }
    let(:user) { create(:user) }

    it 'ends the slug with the tournament tag' do
      expect(described_class.generate_name('Dvorova Team', user.id, tournament)).to eq("dvorova_#{user.id}_ua")
    end

    it 'trims the name to seven characters and folds the case' do
      expect(described_class.generate_name('ЧереZ Край', user.id, tournament)).to eq("череzкр_#{user.id}_ua")
    end

    # the same manager plays the same competition season after season
    it 'counts up when he already carries that slug' do
      create(:team, user: user, name: "dvorova_#{user.id}_ua")

      expect(described_class.generate_name('Dvorova', user.id, tournament)).to eq("dvorova_#{user.id}_ua2")
    end

    it 'keeps counting past the second' do
      create(:team, user: user, name: "dvorova_#{user.id}_ua")
      create(:team, user: user, name: "dvorova_#{user.id}_ua2")

      expect(described_class.generate_name('Dvorova', user.id, tournament)).to eq("dvorova_#{user.id}_ua3")
    end

    it 'leaves another manager carrying the same slug alone' do
      create(:team, user: create(:user), name: "dvorova_#{user.id}_ua")

      expect(described_class.generate_name('Dvorova', user.id, tournament)).to eq("dvorova_#{user.id}_ua")
    end

    # what the slug carried before the tags existed
    it 'falls back to the id the team is about to take' do
      last = create(:team)
      tournament.update!(slug_suffix: '')

      expect(described_class.generate_name('Dvorova', user.id, tournament)).to eq("dvorova_#{user.id}_#{last.id + 1}")
    end

    it 'falls back without a tournament at all' do
      last = create(:team)

      expect(described_class.generate_name('Dvorova', user.id)).to end_with((last.id + 1).to_s)
    end
  end

  describe '#reset' do
    before do
      team.reset
    end

    context 'without players' do
      it 'updates team budget' do
        expect(team.budget).to eq(260)
      end

      it 'updates team transfer slots' do
        expect(team.transfer_slots).to eq(16)
      end
    end

    context 'with players' do
      subject(:team) { create(:team, :with_players) }

      it 'remove team players' do
        expect(team.players.count).to eq(0)
      end

      it 'updates team budget' do
        expect(team.budget).to eq(260)
      end

      it 'updates team transfer slots' do
        expect(team.transfer_slots).to eq(16)
      end
    end
  end

  describe '#league_matches' do
    context 'without matches' do
      it 'returns empty array' do
        expect(team.league_matches).to eq([])
      end
    end

    context 'without league matches' do
      let(:team) { create(:team, :with_matches) }

      it 'returns empty array' do
        expect(team.league_matches).to eq([])
      end
    end

    context 'with league matches' do
      let(:matches) { create_list(:match, 3, host: team, tour: create(:tour, league: team.league)) }

      it 'returns array with matches' do
        expect(team.league_matches).to eq(matches)
      end
    end
  end

  describe '#transfers_by_auction' do
    context 'without transfers' do
      it { expect(team.transfers_by_auction).to eq({}) }
    end

    context 'with transfers of another league' do
      before { create(:transfer, team: team) }

      it { expect(team.transfers_by_auction).to eq({}) }
    end

    context 'with transfers of several auctions' do
      let(:first) { create(:auction, league: team.league, number: 1) }
      let(:second) { create(:auction, league: team.league, number: 2) }
      let!(:early) do
        create(:transfer, team: team, league: team.league, auction: first, created_at: 3.days.ago)
      end
      let!(:late) do
        create(:transfer, team: team, league: team.league, auction: second, created_at: 1.day.ago)
      end

      it 'puts the newest auction first' do
        expect(team.transfers_by_auction.keys).to eq([second, first])
      end

      it 'keeps each auction rows together' do
        expect(team.transfers_by_auction.values).to eq([[late], [early]])
      end
    end

    # Heap order drifts as rows are updated, so the page must not depend on it.
    context 'with rows of one auction saved out of order' do
      let(:auction) { create(:auction, league: team.league, number: 1) }
      let!(:newer) do
        create(:transfer, team: team, league: team.league, auction: auction, created_at: 1.hour.ago)
      end
      let!(:older) do
        create(:transfer, team: team, league: team.league, auction: auction, created_at: 5.hours.ago)
      end

      # An update moves the row in the heap, which is what makes heap order unreliable.
      before { older.update!(price: older.price.to_i + 1) }

      it 'reads newest to oldest inside the auction' do
        expect(team.transfers_by_auction[auction]).to eq([newer, older])
      end
    end

    context 'with a transfer that belongs to no auction' do
      let(:auction) { create(:auction, league: team.league, number: 1) }
      let!(:with_auction) { create(:transfer, team: team, league: team.league, auction: auction) }
      let!(:without_auction) { create(:transfer, team: team, league: team.league, auction: nil) }

      it 'keeps it in its own group at the end' do
        expect(team.transfers_by_auction.keys).to eq([auction, nil])
      end

      it 'still lists it' do
        expect(team.transfers_by_auction[nil]).to eq([without_auction])
      end

      it 'does not drop the ones that have an auction' do
        expect(team.transfers_by_auction[auction]).to eq([with_auction])
      end
    end
  end

  describe '#transfer_leagues' do
    context 'without transfers' do
      it { expect(team.transfer_leagues).to eq([]) }
    end

    context 'with transfers in two seasons' do
      let(:older_league) { create(:league) }

      # Seasons come from the factory and are sorted here rather than pinned to literal years:
      # which of two generated seasons is the newer one is exactly what this example asserts.
      before do
        older, newer = create_list(:season, 2).sort_by(&:start_year)
        older_league.update!(season: older)
        team.league.update!(season: newer)
        create(:transfer, team: team, league: team.league)
        create(:transfer, team: team, league: older_league)
      end

      it 'offers both, newest season first' do
        expect(team.transfer_leagues).to eq([team.league, older_league])
      end

      it 'lists each league once' do
        create(:transfer, team: team, league: older_league)

        expect(team.transfer_leagues.size).to eq(2)
      end
    end
  end

  describe '#tm_price' do
    context 'without players' do
      it 'returns zero' do
        expect(team.tm_price).to eq(0)
      end
    end

    context 'with players' do
      before do
        create_list(:player_team, 5, team: team, player: create(:player, tm_price: 10_000_000))
      end

      it 'returns sum of players TM price' do
        expect(team.tm_price).to eq(50_000_000)
      end
    end
  end

  describe '#logo_path' do
    context 'when logo does not exist' do
      it 'returns default path' do
        expect(team.logo_path).to eq(ActionController::Base.helpers.asset_path('default_logo.png'))
      end
    end

    context 'when logo url exists' do
      let(:team) { create(:team, logo_url: logo_url) }
      let(:logo_url) { 'url/logo.png' }

      it 'returns path to team logo' do
        expect(team.logo_path).to eq(logo_url)
      end
    end
  end

  describe '#next_round' do
    context 'when league without tours' do
      it 'returns nil' do
        expect(team.next_round).to be_nil
      end
    end

    context 'when league with initial tours' do
      it 'returns first initial tour' do
        tours = create_list(:tour, 3, league: team.league)

        expect(team.next_round).to eq(tours.first)
      end
    end

    context 'when league with initial tours and one set_lineup' do
      it 'returns first active tour' do
        create_list(:tour, 3, league: team.league)
        tour = create(:tour, league: team.league, status: :set_lineup)

        expect(team.next_round).to eq(tour)
      end
    end
  end

  describe '#assistant_tour' do
    def tour(number, status)
      create(:tour, league: team.league, number: number, status: status)
    end

    it 'is the tour open for lineups' do
      tour(1, :inactive)
      open_tour = tour(2, :set_lineup)

      expect(team.assistant_tour).to eq(open_tour)
    end

    it 'is the inactive tour with the lowest number while one is being played' do
      tour(1, :locked)
      tour(3, :inactive)
      upcoming = tour(2, :inactive)

      expect(team.assistant_tour).to eq(upcoming)
    end

    it 'is nil when no tour is left to set up' do
      tour(1, :locked)
      tour(2, :closed)

      expect(team.assistant_tour).to be_nil
    end

    it 'is nil without a league' do
      expect(build(:team, league: nil).assistant_tour).to be_nil
    end
  end

  describe '#assistant_available_for?(user)' do
    let(:admin) { create(:admin) }
    let(:team) { create(:team, user: admin) }

    before { create(:set_lineup_tour, league: team.league) if team.league }

    it 'is true for an admin on his own team' do
      expect(team.assistant_available_for?(admin)).to be(true)
    end

    it 'is false for an admin on another team' do
      expect(team.assistant_available_for?(create(:admin))).to be(false)
    end

    it 'is false for an owner who is not an admin' do
      admin.customer!

      expect(team.assistant_available_for?(admin)).to be(false)
    end

    it 'is false without a tour to set up' do
      team.league.tours.each(&:closed!)

      expect(team.reload.assistant_available_for?(admin)).to be(false)
    end

    it 'is false in a fanta league' do
      team.league.tournament.fanta!

      expect(team.assistant_available_for?(admin)).to be(false)
    end

    it 'is false in a national-team tournament' do
      create(:national_team, tournament: team.league.tournament)

      expect(team.assistant_available_for?(admin)).to be(false)
    end

    it 'is false without a league' do
      expect(create(:team, user: admin, league: nil).assistant_available_for?(admin)).to be(false)
    end
  end

  describe '#absences_checked_at(tour)' do
    let(:tour) { create(:set_lineup_tour, league: team.league) }
    let(:players) { create_list(:player, 2) }

    before { players.each { |player| create(:player_team, team: team, player: player) } }

    def match(host_club, checked_at, **)
      create(:tournament_match, tournament_round: tour.tournament_round, host_club: host_club,
                                page_url: '/matches/x', absences_checked_at: checked_at, **)
    end

    it 'is the oldest check among the matches of the squad' do
      oldest = match(players.first.club, 3.hours.ago)
      match(create(:club), 1.hour.ago, guest_club: players.last.club)

      expect(team.absences_checked_at(tour)).to eq(oldest.reload.absences_checked_at)
    end

    it 'is nil while one of them was never checked' do
      match(players.first.club, 1.hour.ago)
      match(players.last.club, nil)

      expect(team.absences_checked_at(tour)).to be_nil
    end

    it 'leaves out matches of other clubs, of other rounds and without a page' do
      checked = match(players.first.club, 1.hour.ago)
      match(create(:club), nil)
      match(players.last.club, nil, tournament_round: create(:tournament_round))
      match(players.last.club, nil, page_url: '')

      expect(team.absences_checked_at(tour)).to eq(checked.reload.absences_checked_at)
    end

    it 'leaves out matches that have started or finished, which are no longer refreshed' do
      checked = match(players.first.club, 1.hour.ago)
      match(players.last.club, nil, status: :finished)
      match(players.last.club, 5.days.ago, status: :live)

      expect(team.absences_checked_at(tour)).to eq(checked.reload.absences_checked_at)
    end

    it 'is nil without matches' do
      expect(team.absences_checked_at(tour)).to be_nil
    end
  end

  describe '#opponent_by_match(match)' do
    context 'when team is host' do
      it 'returns guest team' do
        match = create(:match, host: team, tour: create(:tour, league: team.league))

        expect(team.opponent_by_match(match)).to eq(match.guest)
      end
    end

    context 'when team is guest' do
      it 'returns host team' do
        match = create(:match, guest: team, tour: create(:tour, league: team.league))

        expect(team.opponent_by_match(match)).to eq(match.host)
      end
    end
  end

  describe '#next_opponent' do
    context 'when league without tours and matches' do
      it 'returns nil' do
        expect(team.next_opponent).to be_nil
      end
    end

    context 'when league with tours and without matches' do
      it 'returns nil' do
        create_list(:tour, 3, league: team.league)

        expect(team.next_opponent).to be_nil
      end
    end

    context 'when league with tours and matches and team is host' do
      it 'returns first match guest' do
        matches = create_list(:match, 3, host: team, tour: create(:tour, league: team.league))

        expect(team.next_opponent).to eq(matches.first.guest)
      end
    end

    context 'when league with tours and matches and team is guest' do
      it 'returns first match host' do
        matches = create_list(:match, 3, guest: team, tour: create(:tour, league: team.league))

        expect(team.next_opponent).to eq(matches.first.host)
      end
    end
  end

  describe '#players_not_in(lineup)' do
    context 'without lineup' do
      it 'returns nil' do
        expect(team.players_not_in(nil)).to be_nil
      end
    end

    context 'with lineup' do
      let(:team) { create(:team, :with_lineup) }
      let(:lineup) { team.lineups.last }

      it 'returns players' do
        expect(team.players_not_in(lineup).count).to eq(7)
      end
    end
  end

  describe '#best_lineup' do
    context 'without lineup' do
      it 'returns nil' do
        expect(team.best_lineup).to be_nil
      end
    end

    context 'with lineup' do
      it 'returns lineup with best total score' do
        create(:lineup, :with_team_and_score_six, team: team, tour: create(:closed_tour, league: team.league))
        lineup_two = create(:lineup, :with_team_and_score_seven, team: team, tour: create(:closed_tour, league: team.league))
        create(:lineup, :with_team_and_score_five, team: team, tour: create(:closed_tour, league: team.league))

        expect(team.best_lineup).to eq(lineup_two)
      end
    end
  end

  describe '#vacancies' do
    context 'without players' do
      it 'returns max value' do
        expect(team.vacancies).to eq(Team::MAX_PLAYERS)
      end
    end

    context 'with players' do
      let(:team) { create(:team, :with_15_players) }

      it 'returns number of empty vacancies' do
        expect(team.vacancies).to eq(11)
      end
    end

    context 'with max number of players' do
      let(:team) { create(:team, :with_players) }

      it 'returns zero' do
        expect(team.vacancies).to eq(0)
      end
    end
  end

  describe '#full_squad?' do
    context 'without players' do
      it 'returns false' do
        expect(team.full_squad?).to be(false)
      end
    end

    context 'with players' do
      let(:team) { create(:team, :with_15_players) }

      it 'returns false' do
        expect(team.full_squad?).to be(false)
      end
    end

    context 'with max number of players' do
      let(:team) { create(:team, :with_players) }

      it 'returns true' do
        expect(team.full_squad?).to be(true)
      end
    end
  end

  describe '#vacancies?' do
    context 'without players' do
      it 'returns true' do
        expect(team.vacancies?).to be(true)
      end
    end

    context 'with players' do
      let(:team) { create(:team, :with_15_players) }

      it 'returns true' do
        expect(team.vacancies?).to be(true)
      end
    end

    context 'with max number of players' do
      let(:team) { create(:team, :with_players) }

      it 'returns false' do
        expect(team.vacancies?).to be(false)
      end
    end
  end

  describe '#max_rate' do
    context 'with full budget' do
      it 'returns max_rate value' do
        expect(team.max_rate).to eq(235)
      end
    end

    context 'with few players' do
      let(:team) { create(:team, :with_15_players, budget: 99) }

      it 'returns max_rate value' do
        expect(team.max_rate).to eq(89)
      end
    end

    context 'with max number of players and positive budget' do
      let(:team) { create(:team, :with_players, budget: 13) }

      it 'returns zero' do
        expect(team.max_rate).to eq(0)
      end
    end
  end

  describe '#max_rate_by(auction_bid)' do
    let(:auction_bid) { create(:auction_bid, team: team) }

    context 'with max number of players and positive budget' do
      let(:team) { create(:team, :with_players, budget: 13) }

      it 'returns zero' do
        expect(team.max_rate_by(auction_bid)).to eq(0)
      end
    end

    context 'when first round of primary auction' do
      let(:auction_round) { create(:auction_round, number: 1) }
      let(:auction_bid) { create(:auction_bid, :with_eleven_empty_player_bids, team: team, auction_round: auction_round) }

      context 'with full budget' do
        it 'returns max_rate value for auction_bid' do
          expect(team.max_rate_by(auction_bid)).to eq(210)
        end
      end
    end

    context 'when second round' do
      let(:auction_round) { create(:auction_round, number: 2) }

      context 'with full budget' do
        let(:auction_bid) { create(:auction_bid, :with_full_player_bids, team: team, auction_round: auction_round) }

        it 'returns max_rate value for auction_bid' do
          expect(team.max_rate_by(auction_bid)).to eq(235)
        end
      end

      context 'with few players' do
        let(:team) { create(:team, :with_5_players, budget: 99) }
        let(:auction_bid) { create(:auction_bid, :with_21_empty_player_bids, team: team, auction_round: auction_round) }

        it 'returns max_rate value for auction_bid' do
          expect(team.max_rate_by(auction_bid)).to eq(79)
        end
      end
    end
  end

  describe '#round_budget(auction_round)' do
    context 'when first round of primary auction' do
      let(:auction_round) { create(:auction_round, number: 1) }

      context 'with full budget' do
        it 'returns round budget' do
          expect(team.round_budget(auction_round)).to eq(220)
        end
      end
    end

    context 'when second round' do
      let(:auction_round) { create(:auction_round, number: 2) }

      context 'with full budget' do
        it 'returns round budget' do
          expect(team.round_budget(auction_round)).to eq(260)
        end
      end

      context 'with few players' do
        let(:team) { create(:team, :with_5_players, budget: 140) }

        it 'returns round budget' do
          expect(team.round_budget(auction_round)).to eq(140)
        end
      end
    end
  end

  describe '#reserved_budget(auction_round)' do
    context 'when first round of primary auction' do
      let(:auction_round) { create(:auction_round, number: 1) }

      it 'returns reserved budget' do
        expect(team.reserved_budget(auction_round)).to eq(40)
      end
    end

    context 'when second round' do
      let(:auction_round) { create(:auction_round, number: 2) }

      it 'returns reserved budget' do
        expect(team.reserved_budget(auction_round)).to eq(0)
      end
    end
  end

  describe '#sales_period?' do
    context 'without auctions' do
      it 'returns false' do
        expect(team.sales_period?).to be(false)
      end
    end

    context 'without sales auctions' do
      before do
        create(:auction, league: team.league)
      end

      it 'returns false' do
        expect(team.sales_period?).to be(false)
      end
    end

    context 'with sales auctions' do
      before do
        create(:auction, status: 'sales', league: team.league)
      end

      it 'returns true' do
        expect(team.sales_period?).to be(true)
      end
    end
  end

  describe '#available_transfers' do
    context 'without transfer slots' do
      it 'returns zero' do
        expect(team.available_transfers).to eq(0)
      end
    end

    context 'without auction' do
      let(:team) { create(:team, transfer_slots: Team::TRANSFER_SLOTS) }

      it 'returns zero' do
        expect(team.available_transfers).to eq(0)
      end
    end

    context 'without sales auctions' do
      let(:team) { create(:team, transfer_slots: Team::TRANSFER_SLOTS) }

      before do
        create(:auction, league: team.league)
      end

      it 'returns zero' do
        expect(team.available_transfers).to eq(0)
      end
    end

    context 'with sales auctions with number 1' do
      let(:team) { create(:team, transfer_slots: Team::TRANSFER_SLOTS) }

      before do
        create(:auction, status: 'sales', league: team.league, number: 1)
      end

      it 'returns number of available slots' do
        expect(team.available_transfers).to eq(8)
      end
    end

    context 'with sales auctions with number 2' do
      let(:team) { create(:team, transfer_slots: Team::TRANSFER_SLOTS) }

      before do
        create(:auction, status: 'sales', league: team.league, number: 2)
      end

      it 'returns number of available slots' do
        expect(team.available_transfers).to eq(10)
      end
    end

    context 'with sales auctions with number 5' do
      let(:team) { create(:team, transfer_slots: Team::TRANSFER_SLOTS) }

      before do
        create(:auction, status: 'sales', league: team.league, number: 5)
      end

      it 'returns number of available slots' do
        expect(team.available_transfers).to eq(16)
      end
    end
  end

  describe '#prepared_sales_count' do
    context 'without auctions' do
      it 'returns 0' do
        expect(team.prepared_sales_count).to eq(0)
      end
    end

    context 'without initial or sales auctions' do
      before do
        create(:auction, status: 'blind_bids', league: team.league)
      end

      it 'returns 0' do
        expect(team.prepared_sales_count).to eq(0)
      end
    end

    context 'with initial auction and without transferable players and outgoing transfers' do
      before do
        create(:auction, league: team.league)
      end

      it 'returns 0' do
        expect(team.prepared_sales_count).to eq(0)
      end
    end

    context 'with initial auction and transferable players and without outgoing transfers' do
      let!(:player_teams) { create_list(:player_team, 2, team: team, transfer_status: 'transferable') }

      before do
        create(:auction, league: team.league)
      end

      it 'returns prepared sales count' do
        expect(team.prepared_sales_count).to eq(player_teams.count)
      end
    end

    context 'with sales auction and outgoing transfers and without transferable players' do
      let(:auction) { create(:auction, status: 'sales', league: team.league) }
      let!(:transfers) { create_list(:transfer, 2, team: team, league: team.league, auction: auction, status: 'outgoing') }

      it 'returns prepared sales count' do
        expect(team.prepared_sales_count).to eq(transfers.count)
      end
    end

    context 'with sales auction, outgoing transfers and transferable players' do
      let!(:player_teams) { create_list(:player_team, 2, team: team, transfer_status: 'transferable') }
      let(:auction) { create(:auction, status: 'sales', league: team.league) }
      let!(:transfers) { create_list(:transfer, 2, team: team, league: team.league, auction: auction, status: 'outgoing') }

      it 'returns prepared sales count' do
        expect(team.prepared_sales_count).to eq(transfers.count + player_teams.count)
      end
    end
  end

  describe '#spent_budget(auction)' do
    context 'without auctions' do
      it 'returns 0' do
        expect(team.spent_budget(nil)).to eq(0)
      end
    end

    context 'with auction and without incoming transfers' do
      let(:auction) { create(:auction, league: team.league) }

      it 'returns 0' do
        expect(team.spent_budget(auction)).to eq(0)
      end
    end

    context 'with auction and with incoming transfer on other auction' do
      let(:auction) { create(:auction, league: team.league) }

      before do
        create(:transfer, league: team.league, team: team, price: 77)
      end

      it 'returns 0' do
        expect(team.spent_budget(auction)).to eq(0)
      end
    end

    context 'with auction and incoming transfer' do
      let(:auction) { create(:auction, league: team.league) }
      let!(:transfer) { create(:transfer, auction: auction, league: team.league, team: team, price: 77) }

      it 'returns spent budget value' do
        expect(team.spent_budget(auction)).to eq(transfer.price)
      end
    end
  end

  describe '#dumped_player_ids(auction)' do
    context 'without auction' do
      it 'returns empty array' do
        expect(team.dumped_player_ids(nil)).to eq([])
      end
    end

    context 'with auction and without outgoing transfers' do
      let(:auction) { create(:auction, league: team.league) }

      it 'returns empty array' do
        expect(team.dumped_player_ids(auction)).to eq([])
      end
    end

    context 'with auction and with outgoing transfer on other auction' do
      let(:auction) { create(:auction, league: team.league) }

      before do
        create(:transfer, status: 'outgoing', league: team.league, team: team, price: 77)
      end

      it 'returns empty array' do
        expect(team.dumped_player_ids(auction)).to eq([])
      end
    end

    context 'with auction and outgoing transfer' do
      let(:auction) { create(:auction, league: team.league) }
      let!(:transfer) { create(:transfer, status: 'outgoing', auction: auction, league: team.league, team: team, price: 77) }

      it 'returns spent budget value' do
        expect(team.dumped_player_ids(auction)).to eq([transfer.player_id])
      end
    end
  end

  describe '#avg_ts' do
    context 'without league' do
      let(:team) { create(:team, league: nil) }

      it 'returns zero' do
        expect(team.avg_ts).to eq(0)
      end
    end

    context 'without lineups' do
      it 'returns zero' do
        expect(team.avg_ts).to eq(0)
      end
    end

    context 'without finished lineups' do
      before do
        2.times { create(:lineup, team: team, tour: create(:tour, league: team.league)) }
      end

      context 'without result' do
        it 'returns zero' do
          expect(team.avg_ts).to eq(0)
        end
      end

      context 'with result' do
        before do
          create(:result, team: team, league: team.league, total_score: 143)
        end

        it 'returns zero' do
          expect(team.avg_ts).to eq(0)
        end
      end
    end

    context 'with finished lineups' do
      before do
        2.times { create(:lineup, team: team, tour: create(:closed_tour, league: team.league)) }
      end

      context 'without result' do
        it 'returns zero' do
          expect(team.avg_ts).to eq(0)
        end
      end

      context 'with result' do
        before do
          create(:result, team: team, league: team.league, total_score: 143)
        end

        it 'returns average ts' do
          expect(team.avg_ts).to eq(71.5)
        end
      end
    end
  end

  describe '#avg_points' do
    context 'without league' do
      let(:team) { create(:team, league: nil) }

      it 'returns zero' do
        expect(team.avg_points).to eq(0)
      end
    end

    context 'without lineups' do
      it 'returns zero' do
        expect(team.avg_points).to eq(0)
      end
    end

    context 'without finished lineups' do
      before do
        2.times { create(:lineup, team: team, tour: create(:tour, league: team.league)) }
      end

      context 'without result' do
        it 'returns zero' do
          expect(team.avg_points).to eq(0)
        end
      end

      context 'with result' do
        before do
          create(:result, team: team, league: team.league, points: 55)
        end

        it 'returns zero' do
          expect(team.avg_points).to eq(0)
        end
      end
    end

    context 'with finished lineups' do
      before do
        2.times { create(:lineup, team: team, tour: create(:closed_tour, league: team.league)) }
      end

      context 'without result' do
        it 'returns zero' do
          expect(team.avg_points).to eq(0)
        end
      end

      context 'with result' do
        before do
          create(:result, team: team, league: team.league, points: 55)
        end

        it 'returns zero' do
          expect(team.avg_points).to eq(27.5)
        end
      end
    end
  end

  describe '#league_lineups_number' do
    context 'without league' do
      let(:team) { create(:team, league: nil) }

      it 'returns zero' do
        expect(team.league_lineups_number).to eq(0)
      end
    end

    context 'without lineups' do
      it 'returns zero' do
        expect(team.league_lineups_number).to eq(0)
      end
    end

    context 'without finished lineups' do
      before do
        2.times { create(:lineup, team: team, tour: create(:tour, league: team.league)) }
      end

      it 'returns zero' do
        expect(team.league_lineups_number).to eq(0)
      end
    end

    context 'with finished lineups' do
      before do
        2.times { create(:lineup, team: team, tour: create(:closed_tour, league: team.league)) }
      end

      it 'returns number of lineups' do
        expect(team.league_lineups_number).to eq(2)
      end
    end
  end

  describe '#league_lineups' do
    context 'without league' do
      let(:team) { create(:team, league: nil) }

      it 'returns empty relation' do
        expect(team.league_lineups).to be_empty
      end
    end

    context 'without lineups' do
      it 'returns empty array' do
        expect(team.league_lineups).to eq([])
      end
    end

    context 'without finished lineups' do
      before do
        2.times { create(:lineup, team: team, tour: create(:tour, league: team.league)) }
      end

      it 'returns empty array' do
        expect(team.league_lineups).to eq([])
      end
    end

    context 'with finished lineups' do
      before do
        2.times { create(:lineup, team: team, tour: create(:closed_tour, league: team.league)) }
      end

      it 'returns array with lineups' do
        expect(team.league_lineups.count).to eq(2)
      end
    end
  end

  describe '#league_result' do
    context 'without league' do
      let(:team) { create(:team, league: nil) }

      it 'returns nil' do
        expect(team.league_result).to be_nil
      end
    end

    context 'without results' do
      it 'returns nil' do
        expect(team.league_result).to be_nil
      end
    end

    context 'with lineup from other league' do
      before do
        create(:result, team: team)
      end

      it 'returns nil' do
        expect(team.league_result).to be_nil
      end
    end

    context 'with result from current league' do
      let!(:result) { create(:result, team: team, league: team.league) }

      it 'returns array with lineups' do
        expect(team.league_result).to eq(result)
      end
    end
  end
end
