RSpec.describe League do
  subject(:league) { create(:league) }

  def count_queries(&)
    queries = 0
    counter = ->(_name, _start, _finish, _id, payload) { queries += 1 unless payload[:name] == 'SCHEMA' }
    ActiveSupport::Notifications.subscribed(counter, 'sql.active_record', &)
    queries
  end

  describe 'Associations' do
    it { is_expected.to belong_to(:division).optional }
    it { is_expected.to belong_to(:season) }
    it { is_expected.to belong_to(:tournament) }
    it { is_expected.to have_many(:auctions).dependent(:destroy) }
    it { is_expected.to have_many(:teams).dependent(:destroy) }
    it { is_expected.to have_many(:transfers).dependent(:destroy) }
    it { is_expected.to have_many(:tours).dependent(:destroy) }
    it { is_expected.to have_many(:results).dependent(:destroy) }
  end

  describe 'Validations' do
    it { is_expected.to validate_presence_of :name }
    it { is_expected.to validate_uniqueness_of(:name).scoped_to(:season_id) }

    it { is_expected.to define_enum_for(:auction_type).with_values(%i[blind_bids live]) }
    it { is_expected.to define_enum_for(:cloning_status).with_values(%i[unclonable cloneable]) }
    it { is_expected.to define_enum_for(:status).with_values(%i[initial active archived]) }
    it { is_expected.to define_enum_for(:transfer_status).with_values(%i[closed open]) }
  end

  describe '.without_demo_from_old_seasons' do
    let!(:old_season) { create(:season) }
    let!(:current_season) { create(:season) }

    let!(:demo_in_current) { create(:active_league, season: current_season, demo: true) }
    let!(:demo_in_old) { create(:active_league, season: old_season, demo: true) }
    let!(:regular_in_old) { create(:active_league, season: old_season) }

    it 'includes demo leagues from current season' do
      expect(described_class.without_demo_from_old_seasons).to include(demo_in_current)
    end

    it 'excludes demo leagues from old seasons' do
      expect(described_class.without_demo_from_old_seasons).not_to include(demo_in_old)
    end

    it 'includes non-demo leagues from old seasons' do
      expect(described_class.without_demo_from_old_seasons).to include(regular_in_old)
    end
  end

  describe '#division_with_name' do
    context 'when league without division' do
      it 'returns league name' do
        expect(league.division_with_name).to eq(league.name)
      end
    end

    context 'when league with division' do
      let(:division) { create(:division) }

      before do
        league.update(division: division)
      end

      it 'returns league name with division name' do
        expect(league.division_with_name).to eq("#{league.name} (#{division.name})")
      end
    end
  end

  describe '#all_tours_closed?' do
    context 'when league has no tours' do
      it { expect(league.all_tours_closed?).to be(false) }
    end

    context 'when all tours are closed' do
      before { create_list(:closed_tour, 3, league: league) }

      it { expect(league.all_tours_closed?).to be(true) }
    end

    context 'when some tours are not closed' do
      before do
        create(:closed_tour, league: league)
        create(:tour, league: league)
      end

      it { expect(league.all_tours_closed?).to be(false) }
    end
  end

  describe '#active_tour' do
    context 'when tours does not exist' do
      it 'returns nil' do
        expect(league.active_tour).to be_nil
      end
    end

    context 'when tours exist' do
      it 'returns first set_lineup tour' do
        tours = create_list(:set_lineup_tour, 3, league: league)

        expect(league.active_tour).to eq(tours.first)
      end

      # Once a league is over the round worth showing is the last one played, so closed tours are
      # ranked lowest but ordered backwards among themselves.
      it 'returns the last closed tour when nothing is open' do
        tours = create_list(:closed_tour, 5, league: league)

        expect(league.active_tour).to eq(tours.last)
      end

      # A league can have several tours open at once, and the flag in the left nav must land on the
      # one the manager can act on first. Rank alone leaves same-status tours tied, and a tie without
      # an ORDER BY comes back in Postgres heap order — so the link pointed at whichever row won.
      context 'when several tours of the same status are open' do
        let!(:later) { create(:set_lineup_tour, league: league, number: 9) }
        let!(:earlier) { create(:set_lineup_tour, league: league, number: 4) }

        it 'returns the one with the lowest number' do
          expect(league.active_tour).to eq(earlier)
        end

        it 'does not pick the later of the open tours' do
          expect(league.active_tour).not_to eq(later)
        end

        it 'returns the same tour when the tours are preloaded' do
          preloaded = described_class.includes(:tours).find(league.id)

          expect(preloaded.active_tour).to eq(earlier)
        end

        it 'prefers an open tour over an earlier inactive one' do
          create(:tour, league: league, number: 1)

          expect(league.active_tour).to eq(earlier)
        end
      end

      # A postponed round keeps its number and moves months away, so the number is not the
      # chronology — the round's deadline is.
      context 'when the lower-numbered open tour is played later' do
        let!(:postponed) do
          create(:set_lineup_tour, league: league, number: 2,
                                   tournament_round: create(:tournament_round, deadline: Time.zone.parse('2026-11-04 19:45')))
        end
        let!(:next_up) do
          create(:set_lineup_tour, league: league, number: 8,
                                   tournament_round: create(:tournament_round, deadline: Time.zone.parse('2026-09-26 14:00')))
        end

        it 'returns the tour whose round comes first' do
          expect(league.active_tour).to eq(next_up)
        end

        it 'does not pick the lower-numbered one' do
          expect(league.active_tour).not_to eq(postponed)
        end
      end

      # A locked tour is under way and takes no lineup, so it must never be offered ahead of one
      # still open for changes — even though its deadline has passed and is therefore the earlier.
      context 'when a locked tour and a set_lineup tour are both open' do
        let!(:locked) do
          create(:locked_tour, league: league, number: 7,
                               tournament_round: create(:tournament_round, deadline: Time.zone.parse('2026-09-26 14:00')))
        end
        let!(:open_for_lineups) do
          create(:set_lineup_tour, league: league, number: 8,
                                   tournament_round: create(:tournament_round, deadline: Time.zone.parse('2026-10-03 14:00')))
        end

        it 'returns the set_lineup tour' do
          expect(league.active_tour).to eq(open_for_lineups)
        end

        it 'does not pick the locked one despite its earlier deadline' do
          expect(league.active_tour).not_to eq(locked)
        end

        it 'returns the same tour when the tours are preloaded' do
          preloaded = described_class.includes(:tours).find(league.id)

          expect(preloaded.active_tour).to eq(open_for_lineups)
        end
      end
    end

    context 'when tours are preloaded' do
      let!(:active) do
        create(:closed_tour, league: league, number: 1)
        create(:set_lineup_tour, league: league, number: 2)
      end

      let(:preloaded) { described_class.includes(:tours).find(league.id) }

      it 'picks the same tour as the unloaded query' do
        expect(preloaded.active_tour).to eq(active)
      end

      it 'does not hit the database' do
        preloaded.tours.load

        expect(count_queries { preloaded.active_tour }).to eq(0)
      end

      it 'returns nil without tours' do
        empty = described_class.includes(:tours).find(create(:league).id)

        expect(empty.active_tour).to be_nil
      end
    end
  end

  # The dashboard shows a league's live rounds side by side, which `active_tour` cannot answer: it
  # returns one round, and a league whose last round is still being scored while the next is already
  # open has two the manager can act on.
  describe '#active_tours' do
    it 'is empty without tours' do
      expect(league.active_tours).to eq([])
    end

    it 'puts the open round ahead of the one being played' do
      locked = create(:locked_tour, league: league, number: 7)
      open_for_lineups = create(:set_lineup_tour, league: league, number: 8)

      expect(league.active_tours).to eq([open_for_lineups, locked])
    end

    # A postponed round is a reschedule weeks or months out, so it is not what the manager came
    # to the dashboard for: it is left out, and only a league with nothing else falls back to it.
    it 'leaves a postponed round out' do
      create(:postponed_tour, league: league, number: 7)
      open_for_lineups = create(:set_lineup_tour, league: league, number: 8)

      expect(league.active_tours).to eq([open_for_lineups])
    end

    it 'stops at two' do
      create_list(:set_lineup_tour, 3, league: league)

      expect(league.active_tours.size).to eq(2)
    end

    it 'honours a smaller limit' do
      create_list(:set_lineup_tour, 3, league: league)

      expect(league.active_tours(limit: 1).size).to eq(1)
    end

    # Nothing running leaves the card on the round it showed before: the next one not yet open, or
    # the last one played once the season is over.
    it 'falls back to the active tour when nothing is running' do
      create(:tour, league: league, number: 3)

      expect(league.active_tours).to eq([league.active_tour])
    end

    it 'leaves out a closed round when another is open' do
      create(:closed_tour, league: league, number: 6)
      open_for_lineups = create(:set_lineup_tour, league: league, number: 7)

      expect(league.active_tours).to eq([open_for_lineups])
    end

    context 'when the tours are preloaded' do
      let!(:locked) { create(:locked_tour, league: league, number: 7) }
      let!(:open_for_lineups) { create(:set_lineup_tour, league: league, number: 8) }
      let(:preloaded) { described_class.includes(:tours).find(league.id) }

      it 'picks the same rounds as the unloaded query' do
        expect(preloaded.active_tours).to eq([open_for_lineups, locked])
      end

      it 'does not hit the database' do
        preloaded.tours.load

        expect(count_queries { preloaded.active_tours }).to eq(0)
      end
    end
  end

  describe '#leader' do
    context 'when results does not exist' do
      it 'returns nil' do
        expect(league.leader).to be_nil
      end
    end

    context 'when results exist' do
      it 'returns team which result has more points' do
        create(:result, points: 15, league: league)
        result = create(:result, points: 35, league: league)
        create(:result, points: 24, league: league)

        expect(league.leader).to eq(result.team)
      end
    end
  end

  describe '#chart_data' do
    context 'when league does not have closed tour' do
      it 'returns empty hash' do
        expect(league.chart_data).to eq({})
      end
    end

    context 'when league has closed tour' do
      let!(:result_one) do
        create(:result, team: create(:team, league: league), league: league, history: [nil, { pos: 1 }, { pos: 2 }].to_json)
      end
      let!(:result_two) do
        create(:result, team: create(:team, league: league), league: league, history: [nil, { pos: 2 }, { pos: 1 }].to_json)
      end

      before do
        create(:closed_tour, number: 1, league: league)
        create(:closed_tour, number: 2, league: league)
      end

      it 'returns hash with tour labels' do
        expect(JSON.parse(league.chart_data)['labels']).to eq([1, 2])
      end

      it 'returns hash with teams datasets' do
        expect(JSON.parse(league.chart_data)['datasets']).to eq([{ 'backgroundColor' => '#007bff', 'borderColor' => '#007bff',
                                                                   'data' => [1, 2], 'label' => result_one.team.human_name },
                                                                 { 'backgroundColor' => '#fd7e14', 'borderColor' => '#fd7e14',
                                                                   'data' => [2, 1], 'label' => result_two.team.human_name }])
      end
    end
  end

  describe '#join_code generation' do
    context 'when open_for_join is true' do
      let(:league) { create(:league, open_for_join: true) }

      it 'auto-generates a join_code' do
        expect(league.join_code).to match(/\A[A-Z]{6}\z/)
      end

      it 'generates a unique join_code' do
        other = create(:league, open_for_join: true)
        expect(league.join_code).not_to eq(other.join_code)
      end
    end

    context 'when open_for_join is false' do
      let(:league) { create(:league, open_for_join: false) }

      it 'does not generate a join_code' do
        expect(league.join_code).to be_nil
      end
    end

    context 'when join_code is set manually' do
      let(:league) { create(:league, open_for_join: true, join_code: 'KALITKA') }

      it 'keeps the manually set code' do
        expect(league.join_code).to eq('KALITKA')
      end
    end

    context 'when join_code is set in lowercase' do
      let(:league) { create(:league, open_for_join: true, join_code: 'kalitka') }

      it 'upcases the join_code' do
        expect(league.join_code).to eq('KALITKA')
      end
    end

    context 'when join_code is set to empty string' do
      let(:league) { create(:league, open_for_join: false, join_code: '') }

      it 'normalizes to nil' do
        expect(league.join_code).to be_nil
      end
    end
  end

  describe '#auction_number for fanta' do
    context 'when tournament is fanta' do
      let(:tournament) { create(:fanta_tournament) }

      it 'automatically sets auction_number to 0' do
        league = create(:league, tournament: tournament, auction_number: 5)
        expect(league.auction_number).to eq(0)
      end
    end

    context 'when tournament is mantra' do
      it 'keeps the given auction_number' do
        league = create(:league, auction_number: 5)
        expect(league.auction_number).to eq(5)
      end
    end
  end

  describe '#only_one_default_per_tournament' do
    let(:tournament) { create(:fanta_tournament) }

    context 'when no other default league exists' do
      it 'is valid' do
        league = build(:league, tournament: tournament, open_for_join: true, default_for_join: true)
        expect(league).to be_valid
      end
    end

    context 'when another default league exists in the same tournament' do
      before { create(:league, tournament: tournament, open_for_join: true, default_for_join: true) }

      it 'is invalid' do
        league = build(:league, tournament: tournament, open_for_join: true, default_for_join: true)
        expect(league).not_to be_valid
      end

      it 'adds error on default_for_join' do
        league = build(:league, tournament: tournament, open_for_join: true, default_for_join: true)
        league.valid?
        expect(league.errors[:default_for_join]).to be_present
      end
    end

    context 'when another default league exists in a different tournament' do
      let(:other_tournament) { create(:fanta_tournament) }

      before { create(:league, tournament: other_tournament, open_for_join: true, default_for_join: true) }

      it 'is valid' do
        league = build(:league, tournament: tournament, open_for_join: true, default_for_join: true)
        expect(league).to be_valid
      end
    end
  end

  describe '.serial_order' do
    let!(:league_first) { create(:league) }

    context 'when leagues have no division' do
      it 'orders leagues without division by id ascending' do
        create(:league)
        create(:league)
        ids = described_class.serial_order.where(division: nil).map(&:id)
        expect(ids).to eq(ids.sort)
      end

      it 'places leagues without division after leagues with division' do
        division = create(:division)
        league_with_div = create(:league, division: division)
        serial_ids = described_class.serial_order.map(&:id)
        expect(serial_ids.index(league_with_div.id)).to be < serial_ids.index(league_first.id)
      end
    end

    context 'when leagues have divisions' do
      let(:lower_division) { create(:division, level: 'A', number: 1) }
      let(:higher_division) { create(:division, level: 'A', number: 2) }
      let!(:league_lower_div) { create(:league, division: lower_division) }
      let!(:league_higher_div) { create(:league, division: higher_division) }

      it 'orders leagues with division by division level and number' do
        ids = described_class.serial_order.where.not(division: nil).map(&:id)
        expect(ids.index(league_lower_div.id)).to be < ids.index(league_higher_div.id)
      end
    end
  end
end
