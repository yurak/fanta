RSpec.describe 'Api token authentication' do
  let(:account) { create(:user) }
  let(:token) { ApiToken.issue!(account) }
  let(:bearer) { { 'Authorization' => "Bearer #{token}" } }

  describe 'an endpoint that needs a manager' do
    it 'lets the token through' do
      get '/api/dashboard', headers: bearer

      expect(response).to have_http_status(:ok)
    end

    it 'serves the manager the token belongs to' do
      create(:team, user: account, league: create(:active_league))
      signed_in_elsewhere = create(:user)
      sign_in signed_in_elsewhere

      get '/api/dashboard', headers: bearer

      expect(response.parsed_body['data'].length).to eq(1)
    end

    it 'still accepts the browser session the React app signs in with' do
      sign_in account

      get '/api/dashboard'

      expect(response).to have_http_status(:ok)
    end

    it 'refuses a token that was never issued' do
      get '/api/dashboard', headers: { 'Authorization' => 'Bearer nonsense' }

      expect(response).to have_http_status(:unauthorized)
    end

    it 'refuses a token that has gone idle for too long' do
      token

      travel_to(ApiToken::IDLE_LIFETIME.from_now + 1.day) do
        get '/api/dashboard', headers: bearer

        expect(response).to have_http_status(:unauthorized)
      end
    end

    it 'refuses a header that is not a bearer token' do
      get '/api/dashboard', headers: { 'Authorization' => "Token #{token}" }

      expect(response).to have_http_status(:unauthorized)
    end

    it 'refuses a token the owner revoked by changing the password' do
      token
      account.update!(password: 'a-brand-new-password', password_confirmation: 'a-brand-new-password')

      get '/api/dashboard', headers: bearer

      expect(response).to have_http_status(:unauthorized)
    end

    it 'records that the token was used' do
      freeze_time do
        get '/api/dashboard', headers: bearer

        expect(ApiToken.last.last_used_at).to eq(Time.current)
      end
    end
  end

  # The app sends no Accept header of its own, which resolves to */*. Devise counts that among its
  # navigational formats and answers a redirect to the sign-in page, so an unauthenticated call
  # used to come back as a 302 with an HTML body -- unreadable to a JSON client. Answering here
  # rather than through Warden is what keeps this a 401.
  describe 'a request with no credentials' do
    it 'answers 401 rather than redirecting, whatever the client accepts' do
      get '/api/dashboard', headers: { 'Accept' => '*/*' }

      expect(response).to have_http_status(:unauthorized)
    end

    it 'answers in JSON' do
      get '/api/dashboard', headers: { 'Accept' => '*/*' }

      expect(response.parsed_body['errors'].first['key']).to eq('unauthorized')
    end

    it 'answers 401 to a client that asks for JSON' do
      get '/api/dashboard', headers: { 'Accept' => 'application/json' }

      expect(response).to have_http_status(:unauthorized)
    end
  end

  # Forgery protection is off in the test environment, so these turn it back on: the whole point
  # is what the CSRF filter does, and without it the examples would pass whatever the code said.
  describe 'writing with forgery protection on' do
    let!(:team) { create(:team, user: account, league: create(:active_league)) }

    around do |example|
      was = ActionController::Base.allow_forgery_protection
      ActionController::Base.allow_forgery_protection = true
      example.run
      ActionController::Base.allow_forgery_protection = was
    end

    it 'lets a token through without a CSRF token, which an app has no way to obtain' do
      put '/api/team_order', params: { team_ids: [team.id] }, headers: bearer, as: :json

      expect(response).to have_http_status(:ok)
    end

    it 'still demands one from a browser session' do
      sign_in account

      expect { put '/api/team_order', params: { team_ids: [team.id] }, as: :json }
        .to raise_error(ActionController::InvalidAuthenticityToken)
    end

    # The exemption has to hang on a token that actually authenticated somebody, not on the mere
    # presence of the header. Hanging it on the header would let any page carry a made-up one and
    # ride the visitor's cookie straight through the filter.
    it 'does not let an invented header buy the exemption for a cookie session' do
      sign_in account

      expect do
        put '/api/team_order', params: { team_ids: [team.id] }, as: :json,
                               headers: { 'Authorization' => 'Bearer invented' }
      end.to raise_error(ActionController::InvalidAuthenticityToken)
    end
  end

  describe 'an endpoint that is open to everyone' do
    it 'stays open with no credentials at all' do
      get '/api/tournaments'

      expect(response).to have_http_status(:ok)
    end

    it 'still works when a token is sent anyway' do
      get '/api/tournaments', headers: bearer

      expect(response).to have_http_status(:ok)
    end
  end
end
