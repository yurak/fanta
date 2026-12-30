RSpec.describe 'Manage::Payments' do
  let!(:past_season) { create(:season, start_year: 2025, end_year: 2026) }
  let!(:season) { create(:season, start_year: 2026, end_year: 2027) }
  let(:tournament) { create(:tournament, name: 'England') }

  before { allow(Monobank).to receive(:enabled?).and_return(false) }

  def page
    response.parsed_body.at_css('.admin-payments-page')
  end

  def rows
    page.css('tbody tr')
  end

  def charge_for(name, join: {}, **attributes)
    user = create(:user, name: name)
    create(:join_charge, join: create(:join, :pending, user: user, tournament: tournament, season: season, **join),
                         **attributes)
  end

  context 'when logged out' do
    before { get manage_payments_path }

    it { expect(response).to redirect_to('/users/sign_in') }
  end

  context 'when a regular user is logged in' do
    login_user
    before { get manage_payments_path }

    it { expect(response).to redirect_to(leagues_path) }
  end

  context 'when a moderator is logged in' do
    login_moderator
    before { get manage_payments_path }

    it { expect(response).to redirect_to(leagues_path) }
  end

  context 'when an admin is logged in' do
    login_admin

    it 'renders without charges and links to itself from the nav', :aggregate_failures do
      get manage_payments_path

      expect(page.text).to include(I18n.t('manage.payments.empty'))
      expect(response.parsed_body.css('.manage-nav a').pluck('href').each_cons(2))
        .to include([manage_joins_path, manage_payments_path])
    end

    it 'renders without any season' do
      Season.delete_all
      get manage_payments_path

      expect(response).to be_successful
    end

    context 'with a declined and a successful attempt' do
      before do
        charge = charge_for('Andrii', status: :paid, paid_at: Time.current)
        create(:join_payment, join_charge: charge, status: :failure, invoice_id: 'inv-old', failure_reason: '<b>No money</b>')
        create(:join_payment, join_charge: charge, status: :success, invoice_id: 'inv-new')
        get manage_payments_path
      end

      it 'shows both in one row, newest first', :aggregate_failures do
        expect(rows.size).to eq(1)
        expect(rows.text).to match(%r{Successful.*inv-new.*Declined.*<b>No money</b>.*inv-old}m)
        expect(rows.css('b')).to be_empty
      end
    end

    it 'shows an unpaid charge and one paid by hand', :aggregate_failures do
      charge_for('Andrii', created_at: 1.day.ago)
      charge_for('Olena', status: :paid, paid_at: Time.current, paid_manually: true)
      get manage_payments_path

      expect(rows.map(&:text)).to match([a_string_including('Olena', 'Paid', 'By hand'),
                                         a_string_including('Andrii', 'Not paid', '—')])
    end

    context 'with a double payment and a debt' do
      before do
        charge = charge_for('Andrii', status: :paid, amount: 60_000)
        create_list(:join_payment, 2, join_charge: charge, status: :success)
        charge_for('Olena', amount: 48_000)
        get manage_payments_path(tournament_id: tournament.id)
      end

      it { expect(page.text).to include('1200 ₴').and include('480 ₴') }

      it 'links the refunds to their list', :aggregate_failures do
        link = page.at_css('.payments-refunds-due')
        expect(link.text).to eq('1')

        get link['href']
        expect(rows.map(&:text)).to contain_exactly(a_string_including('Andrii'))
      end
    end

    it 'links the application of the current season to where the actions are' do
      charge = charge_for('Andrii', join: { status: :approved })
      get manage_payments_path

      expect(rows.css('a').pluck('href'))
        .to eq([manage_user_path(charge.join.user), manage_joins_path(tab: 'approved', user_id: charge.join.user_id)])
    end

    it 'shows the application of a past season as plain text', :aggregate_failures do
      charge = charge_for('Andrii', join: { season: past_season, status: :approved })
      get manage_payments_path(season_id: past_season.id)

      expect(rows.text).to include('Approved')
      expect(rows.css('a').pluck('href')).to eq([manage_user_path(charge.join.user)])
    end

    it 'ignores unknown filter values' do
      charge_for('Andrii')
      get manage_payments_path(season_id: 'x', tournament_id: { a: 1 }, state: 'boom', search: { b: 2 })

      expect(rows.size).to eq(1)
    end

    it 'filters by user id and keeps it in the form', :aggregate_failures do
      user = Array.new(2) { charge_for('Andrii').join.user }.first
      get manage_payments_path(user_id: user.id)

      expect(rows.css('a[href*="/manage/users/"]').pluck('href')).to eq([manage_user_path(user)])
      expect(page.at_css('input[name=user_id]')['value']).to eq(user.id.to_s)
    end

    it 'filters by email and keeps it in the form', :aggregate_failures do
      user = Array.new(2) { charge_for('Andrii').join.user }.first
      get manage_payments_path(email: user.email)

      expect(rows.css('a[href*="/manage/users/"]').pluck('href')).to eq([manage_user_path(user)])
      expect(page.at_css('input[name=email]')['value']).to eq(user.email)
    end

    it 'keeps the user id when paging' do
      user = create(:user)
      cups = Array.new(21) { |i| create(:tournament, code: "cup-#{i}") }
      cups.each { |cup| charge_for('Andrii', join: { user: user, tournament: cup }) }
      get manage_payments_path(user_id: user.id)

      expect(page.at_css('a[rel=next]')['href']).to match(/[?&]user_id=#{user.id}(&|\z)/)
    end

    context 'with more than a page' do
      let(:filters) { { season_id: season.id, tournament_id: tournament.id, state: 'unpaid', search: 'andr' } }
      let(:next_page) { page.at_css('a[rel=next]')['href'] }

      before do
        21.times { charge_for('Andrii') }
        get manage_payments_path(filters)
      end

      it { expect(rows.size).to eq(20) }

      it 'keeps the filters', :aggregate_failures do
        expect(Rack::Utils.parse_query(URI(next_page).query)).to include(filters.transform_values(&:to_s).stringify_keys)

        get next_page
        expect(rows.size).to eq(1)
      end
    end

    describe 'queries' do
      def queries
        count = 0
        counter = ->(*, payload) { count += 1 unless payload[:cached] || payload[:name] == 'SCHEMA' }
        ActiveSupport::Notifications.subscribed(counter, 'sql.active_record') { get manage_payments_path }
        count
      end

      def add_rows(count)
        Array.new(count) do |i|
          other = create(:tournament, name: "Cup #{i}")
          charge = charge_for('Andrii', join: { tournament: other }, status: :paid)
          create_list(:join_payment, 2, join_charge: charge, status: :success)
        end
      end

      it 'does not run more of them for more rows' do
        get manage_payments_path
        add_rows(2)
        few = queries
        add_rows(6)

        expect(queries).to eq(few)
      end
    end
  end
end
