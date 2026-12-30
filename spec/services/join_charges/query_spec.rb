RSpec.describe JoinCharges::Query do
  subject(:query) { described_class.new(params) }

  let(:params) { {} }
  let(:england) { create(:tournament, name: 'England') }
  let(:italy) { create(:tournament, name: 'Italy') }
  let!(:past_season) { create(:season, start_year: 2025, end_year: 2026) }
  let!(:season) { create(:season, start_year: 2026, end_year: 2027) }

  def charge_for(name, *payments, join: {}, **attributes)
    user = create(:user, name: name)
    join = create(:join, :pending, user: user, tournament: england, season: season, **join)
    create(:join_charge, join: join, **attributes).tap do |charge|
      payments.each { |status| create(:join_payment, join_charge: charge, status: status) }
    end
  end

  describe '#charges' do
    it 'puts the newest first by payment date, or creation date while unpaid, then by id' do
      time = Time.zone.local(2026, 12, 20, 12)
      oldest = charge_for('Andrii', created_at: time - 3.days)
      paid = charge_for('Olena', status: :paid, created_at: time - 5.days, paid_at: time)
      twins = %w[Maksym Taras].map { |name| charge_for(name, created_at: time - 1.day) }

      expect(query.charges).to eq([paid, *twins.reverse, oldest])
    end

    it 'lists free, unpaid and hand-paid charges' do
      charges = [charge_for('Andrii', amount: 0, status: :paid), charge_for('Olena'),
                 charge_for('Maksym', status: :paid, paid_manually: true)]

      expect(query.charges).to match_array(charges)
    end

    context 'with seasons' do
      let!(:old) { charge_for('Andrii', join: { season: past_season }) }
      let!(:current) { charge_for('Olena') }

      it { expect(query.charges).to contain_exactly(current) }
      it { expect(described_class.new(season_id: past_season.id.to_s).charges).to contain_exactly(old) }

      it 'falls back to the latest season on garbage' do
        ['abc', "#{past_season.id}abc", '9' * 30, { 'a' => 'b' }, ['1']].each do |value|
          expect(described_class.new(season_id: value).charges).to contain_exactly(current)
        end
      end
    end

    context 'with a tournament' do
      let!(:english) { charge_for('Andrii') }
      let!(:italian) { charge_for('Olena', join: { tournament: italy }) }

      it { expect(described_class.new(tournament_id: italy.id.to_s).charges).to contain_exactly(italian) }

      it 'ignores garbage' do
        ['abc', '0', '9' * 30, { 'a' => 'b' }].each do |value|
          expect(described_class.new(tournament_id: value).charges).to contain_exactly(english, italian)
        end
      end
    end

    context 'with a state' do
      include JoinPaymentsHelper

      let(:states) do
        {
          'refund_due' => charge_for('Zorian', :success, :success, status: :paid),
          'free' => charge_for('Zorian', amount: 0, status: :paid),
          'checking' => charge_for('Zorian', :processing),
          'unpaid' => charge_for('Zorian', :failure),
          'paid' => charge_for('Zorian', :success, status: :paid),
          'refunded' => charge_for('Zorian', :reversed, status: :refunded)
        }
      end

      before do
        states
        [{ season: past_season }, { tournament: italy }].each do |join|
          charge_for('Zorian', :success, :success, status: :paid, join: join)
          charge_for('Zorian', join: join)
        end
        charge_for('Olena', :success, :success, status: :paid)
        charge_for('Olena')
      end

      JoinCharge::STATES.each do |state|
        it "finds #{state} together with every other filter", :aggregate_failures do
          filters = { state: state, season_id: season.id.to_s, tournament_id: england.id.to_s, search: 'zori' }
          found = described_class.new(filters).charges

          expect(found).to contain_exactly(states[state])
          expect(found.map { |charge| charge_state(charge).to_s }).to eq([state])
        end
      end

      it 'ignores an unknown one' do
        ['delete_all', { 'a' => 'b' }].each do |value|
          expect(described_class.new(state: value).charges).to match_array(query.charges)
        end
      end
    end

    context 'with a search' do
      let!(:charge) { charge_for('Zor_ian') }
      let!(:other) { charge_for('Zorrian') }

      before { create(:join_payment, join_charge: other, status: :failure, invoice_id: '2612AbC') }

      def found(search)
        described_class.new(search: search).charges
      end

      it { expect(found(' zOR ')).to contain_exactly(charge, other) }
      it { expect(found('r_i')).to contain_exactly(charge) }
      it { expect(found('%')).to be_empty }
      it { expect(found("zorr\0")).to contain_exactly(other) }
      it { expect(found('2612AbC')).to contain_exactly(other) }
      it { expect(found('2612')).to be_empty }
      it { expect(found({ 'a' => 'b' })).to contain_exactly(charge, other) }
    end
  end

  describe 'the user id filter' do
    let!(:charge) { charge_for('Andrii') }
    let(:user_id) { charge.join.user_id.to_s }

    before { charge_for('Andrii') }

    def found(user_id, **filters)
      described_class.new(user_id: user_id, **filters).charges
    end

    it { expect(found(user_id)).to contain_exactly(charge) }
    it { expect(found(" #{user_id} ")).to contain_exactly(charge) }
    it { expect(found('0')).to be_empty }
    it { expect(found('9' * 30)).to be_empty }

    it 'works together with the other filters', :aggregate_failures do
      expect(found(user_id, search: 'andr', state: 'unpaid')).to contain_exactly(charge)
      expect(found(user_id, search: 'olena')).to be_empty
      expect(found(user_id, state: 'paid')).to be_empty
    end

    it 'ignores garbage' do
      ['', 'abc', "#{user_id}abc", { 'a' => 'b' }, [user_id]].each do |value|
        expect(found(value)).to match_array(query.charges)
      end
    end

    it 'counts as a filter but leaves the totals alone', :aggregate_failures do
      filtered = described_class.new(user_id: user_id)

      expect(filtered).to be_filtered
      expect(filtered.outstanding).to eq(query.outstanding)
    end
  end

  describe 'the email filter' do
    let!(:charge) { charge_from('zor_ian@example.com') }

    before { charge_from('zorrian@example.com') }

    def charge_from(email)
      charge_for('Andrii', join: { user: create(:user, name: 'Andrii', email: email) })
    end

    def found(email, **filters)
      described_class.new(email: email, **filters).charges
    end

    it { expect(found(' ZOR_IAN@example.com ')).to contain_exactly(charge) }
    it { expect(found('r_i')).to contain_exactly(charge) }
    it { expect(found("r_i\0")).to contain_exactly(charge) }
    it { expect(found('@example.com')).to match_array(query.charges) }
    it { expect(found('%')).to be_empty }

    it 'works together with the user id and the search', :aggregate_failures do
      user_id = charge.join.user_id.to_s

      expect(found('@example.com', user_id: user_id, search: 'andr')).to contain_exactly(charge)
      expect(found('zorrian', user_id: user_id)).to be_empty
    end

    it 'ignores garbage' do
      ['', ' ', { 'a' => 'b' }, ['zor_ian']].each do |value|
        expect(found(value)).to match_array(query.charges)
      end
    end

    it 'counts as a filter but leaves the totals alone', :aggregate_failures do
      filtered = described_class.new(email: 'nobody')

      expect(filtered).to be_filtered
      expect(filtered.outstanding).to eq(query.outstanding)
    end
  end

  describe 'filter options' do
    it 'offers seasons with charges plus the latest', :aggregate_failures do
      expect(query.seasons).to eq([season])

      charge_for('Andrii', join: { season: past_season })
      expect(described_class.new({}).seasons).to eq([season, past_season])
    end

    it 'offers tournaments with charges in the selected season' do
      charge_for('Olena', join: { tournament: italy })
      charge_for('Andrii')
      create(:join, tournament: create(:tournament), season: season)
      charge_for('Maksym', join: { tournament: create(:tournament), season: past_season })

      expect(query.tournaments).to eq([england, italy])
    end
  end

  describe 'totals' do
    context 'with money from the bank, by hand and a debt' do
      before do
        charge_for('Andrii', :success, :failure, amount: 30_000, status: :paid)
        charge_for('Olena', status: :paid, paid_manually: true)
        charge_for('Maksym', :processing, amount: 48_000)
      end

      it { expect(query).to have_attributes(received: 90_000, outstanding: 48_000, refunds_due: 0) }
    end

    it 'counts neither returned money nor what a rejected manager did not pay', :aggregate_failures do
      charge_for('Andrii', :reversed, status: :refunded, join: { status: :rejected })
      charge_for('Olena', join: { status: :rejected })

      expect(query.received).to eq(0)
      expect(query.outstanding).to eq(0)
    end

    it 'counts a double payment twice', :aggregate_failures do
      charge_for('Andrii', :success, :success, status: :paid)

      expect(query.received).to eq(120_000)
      expect(query.refunds_due).to eq(1)
    end

    it 'adds a hand payment once next to bank payments of the same charge' do
      charge_for('Andrii', :success, :success, status: :paid, paid_manually: true)

      expect(query.received).to eq(180_000)
    end

    context 'with filters' do
      let(:params) { { tournament_id: england.id.to_s, state: 'free', search: 'nobody' } }

      before do
        charge_for('Andrii', :success, status: :paid)
        charge_for('Olena')
        charge_for('Maksym', join: { tournament: italy })
        charge_for('Taras', :success, status: :paid, join: { season: past_season })
      end

      it 'follows season and tournament but not state and search', :aggregate_failures do
        expect(query.charges).to be_empty
        expect(query).to have_attributes(received: 60_000, outstanding: 60_000)
      end
    end
  end

  context 'without any season' do
    before { Season.delete_all }

    it 'is empty', :aggregate_failures do
      expect(query.charges).to be_empty
      expect(query.received).to eq(0)
      expect(query.seasons).to be_empty
    end
  end
end
