RSpec.describe 'Leagues' do
  # `layouts/_left_nav` draws one link per league of the signed-in manager, and each link goes
  # through `League#active_tour`. Resolved from the database that is one query per league, on every
  # page in the app, since the nav is part of the chrome. `ApplicationController#preload_nav_teams`
  # loads the tours up front and the partial must not spawn a fresh relation off the association,
  # which would throw the preload away.
  #
  # Asserted as a property rather than a number: the count must not grow with the number of leagues.
  # An absolute figure would break on any unrelated query added to the page.
  describe 'the nav does not query tours once per league' do
    def tours_queries_in
      n = 0
      sub = ActiveSupport::Notifications.subscribe('sql.active_record') do |_name, _s, _f, _id, payload|
        n += 1 if payload[:sql].to_s.include?('FROM "tours"')
      end
      yield
      ActiveSupport::Notifications.unsubscribe(sub)
      n
    end

    def render_for(team_count)
      user = create(:user)
      leagues = Array.new(team_count) { create(:active_league) }
      leagues.each { |l| create(:team, user: user, league: l) }
      sign_in user
      tours_queries_in { get league_path(leagues.first) }
    end

    it 'costs the same for two leagues as for five' do
      expect(render_for(5)).to eq(render_for(2))
    end
  end

  describe 'GET #index' do
    context 'when user is logged out' do
      before do
        get leagues_path
      end

      it { expect(response).to redirect_to('/users/sign_in') }
      it { expect(response).to have_http_status(:found) }
    end

    context 'when user is logged in' do
      login_user
      before do
        get leagues_path
      end

      it { expect(response).to be_successful }
      it { expect(response).to render_template(:index) }
      it { expect(response).to have_http_status(:ok) }
    end
  end

  describe 'GET #show' do
    let(:league) { create(:league) }

    context 'when user is logged out' do
      before do
        get league_path(league)
      end

      it { expect(response).to redirect_to('/users/sign_in') }
      it { expect(response).to have_http_status(:found) }
    end

    context 'when user is logged in' do
      login_user
      before do
        get league_path(league)
      end

      it { expect(response).to be_successful }
      it { expect(response).to render_template(:show) }
      it { expect(response).to have_http_status(:ok) }
      it { expect(assigns(:league)).not_to be_nil }
      it { expect(assigns(:league)).to eq(league) }
    end
  end
end
