RSpec.describe JoinCharges::Quote do
  subject(:quote) { described_class.call(join) }

  let(:user) { create(:user) }
  let(:tournament) { create(:tournament, subscription_price: 600) }
  let(:other_tournament) { create(:tournament) }
  let!(:older) { create(:season, start_year: 2040, end_year: 2041) }
  let!(:previous) { create(:season, start_year: 2041, end_year: 2042) }
  let!(:current) { create(:season, start_year: 2042, end_year: 2043) }
  let(:join) { create(:join, user: user, tournament: tournament, season: current) }

  def played(tournament:, season:, **attrs)
    league = create(:archived_league, tournament: tournament, season: season, **attrs)
    # The team has since moved on to another league, as teams do.
    create(:result, team: create(:team, user: user, league: nil, tournament: tournament), league: league)
  end

  shared_examples 'a price of' do |amount, kind, percent|
    it { expect(quote).to have_attributes(base_amount: 60_000, amount: amount, discount_kind: kind, discount_percent: percent) }
  end

  context 'without any history' do
    it_behaves_like 'a price of', 30_000, :newcomer, 50
  end

  context 'with only a demo league behind' do
    before { played(tournament: tournament, season: previous, demo: true) }

    it_behaves_like 'a price of', 30_000, :newcomer, 50
  end

  context 'with only a fanta league behind' do
    before { played(tournament: create(:fanta_tournament), season: previous) }

    it_behaves_like 'a price of', 30_000, :newcomer, 50
  end

  context 'with a first season still being played' do
    before { played(tournament: tournament, season: previous, status: :active) }

    it_behaves_like 'a price of', 30_000, :newcomer, 50
  end

  context 'when somebody else has the history' do
    before do
      league = create(:archived_league, tournament: tournament, season: previous)
      create(:result, team: create(:team, :with_user, league: league), league: league)
    end

    it_behaves_like 'a price of', 30_000, :newcomer, 50
  end

  context 'when the manager played another tournament last season' do
    before { played(tournament: other_tournament, season: previous) }

    it_behaves_like 'a price of', 48_000, :new_tournament, 20
  end

  context 'when the manager comes back to this tournament after a gap' do
    before { played(tournament: tournament, season: older) }

    it_behaves_like 'a price of', 48_000, :new_tournament, 20
  end

  context 'when the manager played this tournament last season' do
    before { played(tournament: tournament, season: previous) }

    it_behaves_like 'a price of', 60_000, :none, 0
  end

  it 'keeps the kopecks of an odd price' do
    tournament.update!(subscription_price: 555)

    expect(quote.amount).to eq(27_750)
  end
end
