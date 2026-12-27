RSpec.describe 'Welcome' do
  describe 'GET #index (root)' do
    before do
      get root_path
    end

    context 'when user is logged out' do
      it { expect(response).to be_successful }
      it { expect(response).to render_template(:index) }
      it { expect(response).to have_http_status(:ok) }
    end

    # A manager goes to his board; somebody with nothing to show there goes where there IS something
    # to do. Most accounts are in the second case — the board would be an empty page with no way off
    # it.
    context 'when user is logged in and plays an active league' do
      let(:user) { create(:user) }

      before do
        create(:team, user: user, league: create(:active_league))
        sign_in user
        get root_path
      end

      it { expect(response).to redirect_to(dashboard_path) }
      it { expect(response).to have_http_status(:found) }
    end

    context 'when user is logged in with no active league' do
      login_user
      before do
        get root_path
      end

      it { expect(response).to redirect_to(joins_path) }
    end

    context 'when user is logged in and every league of his is archived' do
      let(:user) { create(:user) }

      before do
        create(:team, user: user, league: create(:archived_league))
        sign_in user
        get root_path
      end

      it { expect(response).to redirect_to(joins_path) }
    end
  end

  describe 'GET #about' do
    before do
      get about_path
    end

    it { expect(response).to be_successful }
    it { expect(response).to render_template(:about) }
    it { expect(response).to have_http_status(:ok) }
  end

  describe 'GET #contact' do
    before do
      get contact_path
    end

    it { expect(response).to be_successful }
    it { expect(response).to render_template(:contact) }
    it { expect(response).to have_http_status(:ok) }
  end

  describe 'GET #guide' do
    before do
      get guide_path
    end

    it { expect(response).to be_successful }
    it { expect(response).to render_template(:guide) }
    it { expect(response).to have_http_status(:ok) }
  end

  describe 'GET #rules' do
    before do
      get rules_path
    end

    it { expect(response).to be_successful }
    it { expect(response).to render_template(:rules) }
    it { expect(response).to have_http_status(:ok) }
  end

  describe 'GET #fees' do
    before do
      create(:tournament, name: 'Pricedcup', subscription_price: 777)
      create(:tournament, name: 'Unpricedcup')
      get fees_path
    end

    it 'lists priced tournaments only', :aggregate_failures do
      expect(response.body).to include('777').and include('Pricedcup')
      expect(response.body).not_to include('Unpricedcup')
    end

    it { expect(response).to be_successful }
    it { expect(response).to render_template(:fees) }
    it { expect(response).to have_http_status(:ok) }
  end

  describe 'GET #terms' do
    before do
      get terms_path
    end

    it { expect(response).to be_successful }
    it { expect(response).to render_template(:terms) }
    it { expect(response).to have_http_status(:ok) }
  end

  describe 'GET #oferta' do
    before do
      get oferta_path
    end

    it { expect(response).to be_successful }
    it { expect(response).to render_template(:oferta) }
    it { expect(response).to have_http_status(:ok) }
  end

  describe 'GET #privacy' do
    before do
      get privacy_path
    end

    it { expect(response).to be_successful }
    it { expect(response).to render_template(:privacy) }
    it { expect(response).to have_http_status(:ok) }
  end
end
