module Api
  class SessionsController < ActionController::API
    include SignInThrottle

    INVALID_CREDENTIALS_KEY = 'invalid_credentials'.freeze
    INVALID_CREDENTIALS_MSG = 'Wrong email or password'.freeze
    INACTIVE_KEY = 'inactive_account'.freeze
    INACTIVE_MSG = 'This account cannot sign in yet'.freeze
    THROTTLED_KEY = 'too_many_requests'.freeze
    THROTTLED_MSG = 'Too many sign-in attempts, try again later'.freeze

    def show
      token = ApiToken.authenticate(bearer_token)

      return unauthorized unless token

      render json: { data: { user: user_payload(token.user) } }
    end

    def create
      user = User.find_by(email: sign_in_email)

      return invalid_credentials unless user&.valid_password?(password_param)
      return inactive_account(user) unless user.active_for_authentication?

      render json: { data: issued_session(user) }, status: :created
    end

    def destroy
      ApiToken.locate(bearer_token)&.destroy

      head :no_content
    end

    private

    def issued_session(user)
      { token: ApiToken.issue!(user, **client_details), user: user_payload(user) }
    end

    def user_payload(user)
      { id: user.id, name: user.name, email: user.email, locale: user.locale }
    end

    def client_details
      { name: credentials[:device], platform: credentials[:platform],
        os_version: credentials[:os_version], app_version: credentials[:app_version] }
    end

    def credentials
      @credentials ||= params.fetch(:user, {})
                             .permit(:password, :device, :platform, :os_version, :app_version)
    end

    def password_param
      credentials[:password].to_s
    end

    def bearer_token
      request.authorization.to_s[/\ABearer[[:space:]]+(\S+)\z/i, 1]
    end

    # The same body the rest of /api answers with, so the app needs one handler for a dead token
    # whichever endpoint it was reaching for.
    def unauthorized
      render_error(Api::ApplicationController::UNAUTHORIZED_KEY,
                   Api::ApplicationController::UNAUTHORIZED_MSG, :unauthorized)
    end

    def invalid_credentials
      render_error(INVALID_CREDENTIALS_KEY, INVALID_CREDENTIALS_MSG, :unauthorized)
    end

    def inactive_account(user)
      message = I18n.t(user.inactive_message, scope: 'devise.failure', default: INACTIVE_MSG)

      render_error(INACTIVE_KEY, message, :forbidden)
    end

    def throttled(window)
      response.headers['Retry-After'] = window.to_i.to_s

      render_error(THROTTLED_KEY, THROTTLED_MSG, :too_many_requests)
    end

    def render_error(key, message, status)
      render json: { errors: [{ key: key, message: message }] }, status: status
    end
  end
end
