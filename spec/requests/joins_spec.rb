RSpec.describe 'Joins' do
  describe 'GET #index' do
    context 'when user is logged out' do
      before { get joins_path }

      it { expect(response).to redirect_to('/users/sign_in') }
    end

    context 'when user is logged in' do
      let(:user) { create(:user) }

      before { sign_in user }

      context 'with open mantra tournaments' do
        let!(:tournament) { create(:tournament) }

        before { get joins_path }

        it { expect(response).to be_successful }
        it { expect(response).to render_template(:index) }

        it 'shows available tournaments' do
          expect(response.body).to include(CGI.escapeHTML(tournament.name))
        end
      end

      context 'when user has a non-rejected join for a tournament' do
        let!(:tournament) { create(:tournament) }

        before do
          create(:join, :pending, user: user, tournament: tournament)
          get joins_path
        end

        it 'excludes that tournament from available list' do
          expect(controller.instance_variable_get(:@tournaments).map(&:id)).not_to include(tournament.id)
        end
      end

      context 'when user has an active team in a tournament' do
        let(:tournament) { create(:tournament) }
        let(:league) { create(:active_league, tournament: tournament) }

        before do
          create(:team, league: league, user: user)
          get joins_path
        end

        it 'excludes that tournament from available list' do
          expect(controller.instance_variable_get(:@tournaments).map(&:id)).not_to include(tournament.id)
        end

        it 'sets @has_active_leagues to true' do
          expect(assigns(:has_active_leagues)).to be(true)
        end
      end

      context 'when user has no active leagues' do
        before { get joins_path }

        it 'sets @has_active_leagues to false' do
          expect(assigns(:has_active_leagues)).to be(false)
        end
      end

      context 'when user has an approved join from a previous season' do
        let!(:tournament) { create(:tournament) }

        before do
          past_season = create(:season, start_year: 2023, end_year: 2024)
          create(:season, start_year: 2024, end_year: 2025) # current (latest) season
          create(:join, :approved, user: user, tournament: tournament, team: create(:team), season: past_season)
          get joins_path
        end

        it 'still includes that tournament in the available list for the new season' do
          expect(controller.instance_variable_get(:@tournaments).map(&:id)).to include(tournament.id)
        end
      end

      context 'when user has a rejected join for a tournament' do
        let!(:tournament) { create(:tournament) }

        before do
          create(:join, :rejected, user: user, tournament: tournament)
          get joins_path
        end

        it 'still includes that tournament in available list' do
          expect(controller.instance_variable_get(:@tournaments).map(&:id)).to include(tournament.id)
        end
      end

      context 'when tournament has open_join: false' do
        let!(:closed_tournament) { create(:tournament, open_join: false) }

        before { get joins_path }

        it 'does not include closed tournament in available list' do
          expect(controller.instance_variable_get(:@tournaments).map(&:id)).not_to include(closed_tournament.id)
        end
      end

      context 'with existing non-rejected joins' do
        let(:tournament) { create(:tournament) }
        let!(:join) { create(:join, :pending, user: user, tournament: tournament) }

        before { get joins_path }

        it 'exposes user joins' do
          expect(controller.instance_variable_get(:@user_joins)).to include(join)
        end
      end

      context 'when join bid is attached to an auction round (after league activation)' do
        let(:team) { create(:team) }
        let(:bid) { create(:auction_bid, team: team) }

        before do
          create(:join, :pending, user: user, auction_bid: bid, team: team)
          get joins_path
        end

        it { expect(response).to be_successful }
        it { expect(response).to render_template(:index) }
      end

      context 'with rejected joins' do
        let!(:rejected_join) { create(:join, :rejected, user: user) }

        before { get joins_path }

        it 'excludes rejected joins from user joins list' do
          expect(controller.instance_variable_get(:@user_joins)).not_to include(rejected_join)
        end
      end

      context 'with approved joins' do
        let!(:approved_join) { create(:join, :approved, user: user) }

        before { get joins_path }

        it 'excludes approved joins from user joins list' do
          expect(controller.instance_variable_get(:@user_joins)).not_to include(approved_join)
        end
      end

      describe 'the payments block' do
        let(:past_season) { create(:season, start_year: 2023, end_year: 2024) }
        let(:current_season) { create(:season, start_year: 2024, end_year: 2025) }
        let(:england) { create(:tournament, name: 'England') }
        let(:page) { response.parsed_body }
        let(:rows) { page.css('.join-history-item').map { |row| row.text.squish } }

        before do
          allow(Monobank).to receive(:enabled?).and_return(false)
          past_season
          current_season
        end

        def label(key)
          I18n.t("join.payment.#{key}", locale: user.locale)
        end

        def join_of(owner, status, season: current_season, tournament: england)
          create(:join, status, user: owner, tournament: tournament, season: season)
        end

        def pay_for_new_tournament(season)
          charge = create(:join_charge, :paid, join: join_of(user, :approved, season: season, tournament: create(:tournament)))
          create(:join_payment, join_charge: charge, status: :success)
        end

        def count_queries(&)
          queries = 0
          counter = ->(*, payload) { queries += 1 unless payload[:name] == 'SCHEMA' }
          ActiveSupport::Notifications.subscribed(counter, 'sql.active_record', &)
          queries
        end

        it 'is absent without payments', :aggregate_failures do
          create(:join_charge, join: join_of(user, :pending))
          get joins_path

          expect(page.css('.join-history')).to be_empty
          expect(response.body).not_to include(label('history.title'))
        end

        context 'with payments in two seasons' do
          before do
            create(:join_charge, :paid, join: join_of(user, :approved), amount: 30_000, paid_at: Time.utc(2024, 9, 2, 12))
            create(:join_charge, :paid, join: join_of(user, :approved, season: past_season), paid_at: Time.utc(2023, 9, 2, 12))
            get joins_path
          end

          it { expect(page.css('.join-history .join-card-title').text).to eq(label('history.title')) }

          it 'shows both, the newest first' do
            expect(rows).to eq(["England 2024/2025 · 02/09/24 300 ₴ #{label('state.paid')}",
                                "England 2023/2024 · 02/09/23 600 ₴ #{label('state.paid')}"])
          end
        end

        it 'never shows payments of somebody else' do
          create(:join_charge, :paid, join: join_of(create(:user), :approved))
          get joins_path

          expect(rows).to be_empty
        end

        it 'tells a rejected manager that the money is coming back', :aggregate_failures do
          create(:join_charge, :paid_manually, join: join_of(user, :rejected))
          get joins_path

          expect(rows).to contain_exactly(a_string_ending_with("600 ₴ #{label('history.refund_due')}"))
          expect(rows.first).not_to include(label('state.refund_due'))
        end

        context 'with a declined and a successful attempt' do
          before do
            charge = create(:join_charge, :paid, join: join_of(user, :approved))
            create(:join_payment, join_charge: charge, invoice_id: 'declined-1', status: :failure, failure_reason: 'No funds')
            create(:join_payment, join_charge: charge, invoice_id: 'settled-1', status: :success)
            get joins_path
          end

          it { expect(rows.size).to eq(1) }
          it { expect(response.body).not_to match(/declined-1|settled-1|No funds/) }
          it { expect(page.css('.join-history a')).to be_empty }
        end

        it 'shares the column with the applications', :aggregate_failures do
          create(:join_charge, :paid, join: join_of(user, :pending))
          get joins_path

          expect(page.css('.join-content-grid > .join-col').size).to eq(2)
          expect(page.css('.join-col:first-child > .join-tournaments-list + .join-history')).to be_one
          expect(page.css('.join-payment-line').text.squish).to eq("600 ₴ #{label('state.paid')}")
        end

        it 'has the column to itself without applications', :aggregate_failures do
          create(:join_charge, :paid, join: join_of(user, :approved))
          get joins_path

          expect(page.css('.join-content-grid > .join-col').size).to eq(2)
          expect(page.css('.join-col:first-child > *').pluck('class')).to eq(['join-history'])
        end

        context 'with one payment already shown' do
          before do
            pay_for_new_tournament(current_season)
            get joins_path
          end

          it 'takes no more queries for more payments', :aggregate_failures do
            single = count_queries { get joins_path }
            [past_season, past_season, current_season].each { |season| pay_for_new_tournament(season) }

            expect(count_queries { get joins_path }).to eq(single)
            expect(rows.size).to eq(4)
          end
        end
      end
    end
  end

  describe 'GET #show' do
    let(:user) { create(:user) }
    let(:tournament) { create(:tournament) }
    let(:team) { create(:team) }

    context 'when user is logged out' do
      let(:join) { create(:join, tournament: tournament, team: team) }

      before { get join_path(join) }

      it { expect(response).to redirect_to('/users/sign_in') }
    end

    context 'when user is logged in' do
      before { sign_in user }

      context 'when join belongs to current user' do
        let(:join) { create(:join, user: user, tournament: tournament, team: team) }

        before { get join_path(join) }

        it { expect(response).to be_successful }
        it { expect(response).to render_template(:show) }

        it 'assigns the join' do
          expect(assigns(:join)).to eq(join)
        end
      end

      context 'when join belongs to another user' do
        let(:join) { create(:join, user: create(:user), tournament: tournament, team: team) }

        before { get join_path(join) }

        it { expect(response).to redirect_to(joins_path) }
      end

      context 'when join does not exist' do
        before { get join_path(0) }

        it { expect(response).to redirect_to(joins_path) }
      end
    end
  end
end
