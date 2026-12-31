module SignInThrottle
  extend ActiveSupport::Concern

  SCOPE = 'sign-in'.freeze
  STORE = Rails.cache
  IP_ATTEMPTS = 20
  IP_WINDOW = 5.minutes
  ACCOUNT_ATTEMPTS = 5
  ACCOUNT_WINDOW = 15.minutes

  included do
    rate_limit to: IP_ATTEMPTS, within: IP_WINDOW, name: 'ip', scope: SCOPE, only: :create,
               store: STORE, prepend: true,
               by: -> { request.remote_addr },
               with: -> { throttled(IP_WINDOW) }

    rate_limit to: ACCOUNT_ATTEMPTS, within: ACCOUNT_WINDOW, name: 'account', scope: SCOPE,
               only: :create, store: STORE, prepend: true,
               by: -> { sign_in_email },
               with: -> { throttled(ACCOUNT_WINDOW) }
  end

  private

  def sign_in_email
    params.dig(:user, :email).to_s.strip.downcase
  end
end
