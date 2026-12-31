require 'swagger_helper'

RSpec.describe 'Api::Sessions' do
  let(:account) { create(:user) }
  let(:password) { account.password }

  # Every failed attempt counts against the throttles, and the test cache store outlives the
  # process, so without this the second run of the file would start part-way through the budget.
  before { SignInThrottle::STORE.clear }

  def sign_in_with(email:, password:, **client)
    post '/api/session',
         params: { user: { email: email, password: password }.merge(client.compact) }, as: :json
  end

  path '/api/session' do
    post('exchange an email and password for an API token') do
      tags 'Sessions'
      consumes 'application/json'
      produces 'application/json'
      parameter name: :credentials, in: :body, schema: {
        type: :object,
        properties: { user: { type: :object,
                              properties: { email: { type: :string }, password: { type: :string },
                                            device: { type: :string }, platform: { type: :string },
                                            os_version: { type: :string },
                                            app_version: { type: :string } },
                              required: %w[email password] } },
        required: %w[user]
      }

      let(:credentials) { { user: { email: account.email, password: password } } }

      response 201, 'Signed in' do
        schema type: :object,
               properties: {
                 data: {
                   type: :object,
                   properties: {
                     token: { type: :string },
                     user: { type: :object,
                             properties: { id: { type: :integer }, name: { type: :string },
                                           email: { type: :string }, locale: { type: :string } } }
                   }
                 }
               }

        run_test! do |response|
          expect(response.parsed_body.dig('data', 'user', 'id')).to eq(account.id)
        end

        it 'hands back a token that works' do
          sign_in_with(email: account.email, password: password)
          token = response.parsed_body.dig('data', 'token')

          get '/api/dashboard', headers: { 'Authorization' => "Bearer #{token}" }

          expect(response).to have_http_status(:ok)
        end

        it 'stores the digest rather than the token' do
          sign_in_with(email: account.email, password: password)

          expect(ApiToken.last.digest).not_to eq(response.parsed_body.dig('data', 'token'))
        end

        it 'names the token after the device the app reports' do
          sign_in_with(email: account.email, password: password, device: 'Pixel 8')

          expect(ApiToken.last.name).to eq('Pixel 8')
        end

        it 'records the platform, the OS and the build the app is running' do
          sign_in_with(email: account.email, password: password, platform: 'android',
                       os_version: '14', app_version: '1.4.2')

          expect(ApiToken.last).to have_attributes(platform: 'android', os_version: '14',
                                                   app_version: '1.4.2')
        end

        it 'signs in an app that reports nothing about itself' do
          sign_in_with(email: account.email, password: password)

          expect(response).to have_http_status(:created)
        end

        it 'accepts the email as typed, case and padding included' do
          sign_in_with(email: "  #{account.email.upcase} ", password: password)

          expect(response).to have_http_status(:created)
        end
      end

      response 401, 'Wrong email or password' do
        let(:credentials) { { user: { email: account.email, password: 'wrong' } } }

        run_test!

        # An endpoint that answered differently for an address it knows would be a way to harvest
        # them, so the two answers have to be the same byte for byte.
        it 'answers an unknown address exactly as it answers a wrong password' do
          sign_in_with(email: account.email, password: 'wrong')
          wrong_password = [response.status, response.parsed_body]

          sign_in_with(email: 'nobody@example.com', password: 'wrong')

          expect([response.status, response.parsed_body]).to eq(wrong_password)
        end

        it 'issues no token' do
          sign_in_with(email: account.email, password: 'wrong')

          expect(ApiToken.count).to be_zero
        end

        it 'refuses a blank password against an account that has one' do
          sign_in_with(email: account.email, password: '')

          expect(response).to have_http_status(:unauthorized)
        end
      end

      response 403, 'The account cannot sign in yet' do
        let(:account) { create(:user, confirmed_at: nil) }
        let(:credentials) { { user: { email: account.email, password: password } } }

        run_test! do |response|
          expect(response.parsed_body['errors'].first['key']).to eq('inactive_account')
        end

        it 'issues no token to an unconfirmed account' do
          sign_in_with(email: account.email, password: password)

          expect(ApiToken.count).to be_zero
        end
      end

      response 429, 'Too many attempts' do
        let(:credentials) { { user: { email: account.email, password: 'wrong' } } }

        before do
          SignInThrottle::ACCOUNT_ATTEMPTS.times do
            sign_in_with(email: account.email, password: 'wrong')
          end
        end

        run_test! do |response|
          expect(response.headers['Retry-After']).to eq(SignInThrottle::ACCOUNT_WINDOW.to_i.to_s)
        end

        # The address throttle alone would miss an attack spread over many hosts, which is the
        # shape a password-stuffing run actually has.
        it 'keeps refusing the right password once the account budget is spent' do
          sign_in_with(email: account.email, password: password)

          expect(response).to have_http_status(:too_many_requests)
        end

        it 'leaves a different account reachable from the same address' do
          other = create(:user)

          sign_in_with(email: other.email, password: other.password)

          expect(response).to have_http_status(:created)
        end
      end
    end

    get('who the token belongs to') do
      tags 'Sessions'
      produces 'application/json'
      description 'This is what the app calls on a cold start, to find out whether the stored ' \
                  'token is still good and who it belongs to.'
      parameter name: :Authorization, in: :header, type: :string, required: true

      response 200, 'The token is live' do
        schema type: :object,
               properties: {
                 data: {
                   type: :object,
                   properties: {
                     user: { type: :object,
                             properties: { id: { type: :integer }, name: { type: :string },
                                           email: { type: :string }, locale: { type: :string } } }
                   }
                 }
               }

        let(:token) { ApiToken.issue!(account) }
        let(:Authorization) { "Bearer #{token}" } # rubocop:disable RSpec/VariableName

        run_test! do |response|
          expect(response.parsed_body.dig('data', 'user', 'id')).to eq(account.id)
        end

        it 'does not hand out a second token' do
          expect(account.api_tokens.count).to eq(1)
        end

        # The cold start is a use, so it has to move the sliding expiry -- otherwise an app
        # someone opens every week still lapses at ninety days.
        it 'counts as using the token' do
          expect(ApiToken.last.last_used_at).to be_present
        end
      end

      response 401, 'The token is gone' do
        let(:Authorization) { 'Bearer nonsense' } # rubocop:disable RSpec/VariableName

        run_test!

        it 'answers the same key the rest of the API answers with' do
          get '/api/session', headers: { 'Authorization' => 'Bearer nonsense' }
          from_session = response.parsed_body

          get '/api/dashboard', headers: { 'Authorization' => 'Bearer nonsense' }

          expect(response.parsed_body).to eq(from_session)
        end

        it 'refuses a token that has gone idle for too long' do
          token = ApiToken.issue!(account)

          travel_to(ApiToken::IDLE_LIFETIME.from_now + 1.day) do
            get '/api/session', headers: { 'Authorization' => "Bearer #{token}" }

            expect(response).to have_http_status(:unauthorized)
          end
        end

        it 'refuses a token the owner revoked by signing out' do
          token = ApiToken.issue!(account)
          delete '/api/session', headers: { 'Authorization' => "Bearer #{token}" }

          get '/api/session', headers: { 'Authorization' => "Bearer #{token}" }

          expect(response).to have_http_status(:unauthorized)
        end
      end
    end

    delete('revoke the token the request carries') do
      tags 'Sessions'
      produces 'application/json'
      description 'Send the token to revoke as `Authorization: Bearer <token>`. ' \
                  'Answers 204 whether or not the token is still valid.'

      response 204, 'Signed out' do
        run_test!

        it 'revokes the token it was given' do
          token = ApiToken.issue!(account)

          delete '/api/session', headers: { 'Authorization' => "Bearer #{token}" }

          expect(ApiToken.authenticate(token)).to be_nil
        end

        it 'leaves the other devices signed in' do
          kept = ApiToken.issue!(account)
          dropped = ApiToken.issue!(account)

          delete '/api/session', headers: { 'Authorization' => "Bearer #{dropped}" }

          expect(ApiToken.authenticate(kept).user).to eq(account)
        end

        # Signing out is the app clearing its own storage; an already-dead token must not make
        # that fail, or the app is stuck holding a token it cannot get rid of.
        it 'accepts a token it does not know' do
          delete '/api/session', headers: { 'Authorization' => 'Bearer nonsense' }

          expect(response).to have_http_status(:no_content)
        end

        it 'accepts a request with no token at all' do
          delete '/api/session'

          expect(response).to have_http_status(:no_content)
        end
      end
    end
  end

  # Outside the rswag block on purpose: it submits a request of its own before each example there,
  # which would be a third sign-in here.
  describe 'signing in from a second device' do
    it 'issues a separate token per sign-in, so signing out on one leaves the other alone' do
      2.times { sign_in_with(email: account.email, password: password) }

      expect(account.api_tokens.count).to eq(2)
    end

    it 'gives the two devices different tokens' do
      sign_in_with(email: account.email, password: password)
      first = response.parsed_body.dig('data', 'token')

      sign_in_with(email: account.email, password: password)

      expect(response.parsed_body.dig('data', 'token')).not_to eq(first)
    end
  end

  describe 'the address throttle' do
    it 'refuses once the address has spent its budget, whatever account it tries' do
      (SignInThrottle::IP_ATTEMPTS + 1).times do |n|
        sign_in_with(email: "user#{n}@example.com", password: 'wrong')
      end

      expect(response).to have_http_status(:too_many_requests)
    end

    it 'says how long to wait' do
      (SignInThrottle::IP_ATTEMPTS + 1).times do |n|
        sign_in_with(email: "user#{n}@example.com", password: 'wrong')
      end

      expect(response.headers['Retry-After']).to eq(SignInThrottle::IP_WINDOW.to_i.to_s)
    end
  end
end
