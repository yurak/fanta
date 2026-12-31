RSpec.describe 'Users::Sessions' do
  let(:account) { create(:user) }

  before { SignInThrottle::STORE.clear }

  def sign_in_with(email:, password:)
    post '/users/sign_in', params: { user: { email: email, password: password } }
  end

  describe 'signing in' do
    # Asserted on who Warden ended up with rather than on the landing path, which is the app's
    # own setting and no business of this spec.
    it 'still works, which the throttle must not get in the way of' do
      sign_in_with(email: account.email, password: account.password)

      expect(request.env['warden'].user).to eq(account)
    end

    it 'still refuses a wrong password' do
      sign_in_with(email: account.email, password: 'wrong')

      expect(response.body).to include(I18n.t('devise.failure.invalid', authentication_keys: 'Email'))
    end
  end

  describe 'the address throttle' do
    before do
      SignInThrottle::IP_ATTEMPTS.times do |n|
        sign_in_with(email: "user#{n}@example.com", password: 'wrong')
      end
    end

    it 'sends the next attempt back to the sign-in page' do
      sign_in_with(email: 'one-more@example.com', password: 'wrong')

      expect(response).to redirect_to(new_user_session_path)
    end

    it 'says what happened' do
      sign_in_with(email: 'one-more@example.com', password: 'wrong')

      expect(flash[:alert]).to eq(I18n.t('devise.failure.throttled'))
    end

    it 'says how long to wait' do
      sign_in_with(email: 'one-more@example.com', password: 'wrong')

      expect(response.headers['Retry-After']).to eq(SignInThrottle::IP_WINDOW.to_i.to_s)
    end
  end

  describe 'the account throttle' do
    before do
      SignInThrottle::ACCOUNT_ATTEMPTS.times { sign_in_with(email: account.email, password: 'wrong') }
    end

    # Asserted on the session rather than on the redirect, and that is the whole point: the first
    # version of this throttle redirected correctly AND signed the user in, because
    # `ApplicationController`'s `authenticate_user!` runs before a plain `before_action` and
    # authenticates straight from the posted params. A spec that only checked the redirect passed.
    it 'refuses even the right password once the budget is spent' do
      sign_in_with(email: account.email, password: account.password)

      expect(request.env['warden'].user).to be_nil
    end

    it 'leaves another account reachable from the same address' do
      other = create(:user)

      sign_in_with(email: other.email, password: other.password)

      expect(request.env['warden'].user).to eq(other)
    end
  end

  # One budget, not two. Throttling the two sign-in paths separately would hand an attacker the
  # sum of both, and the web form is the easier of the two to point a script at.
  describe 'the budget the web form shares with the app' do
    it 'counts an attempt made through the API' do
      SignInThrottle::ACCOUNT_ATTEMPTS.times do
        post '/api/session', params: { user: { email: account.email, password: 'wrong' } }, as: :json
      end

      sign_in_with(email: account.email, password: account.password)

      expect(request.env['warden'].user).to be_nil
    end

    it 'counts an attempt made through the web form' do
      SignInThrottle::ACCOUNT_ATTEMPTS.times { sign_in_with(email: account.email, password: 'wrong') }

      post '/api/session', params: { user: { email: account.email, password: account.password } },
                           as: :json

      expect(response).to have_http_status(:too_many_requests)
    end
  end
end
