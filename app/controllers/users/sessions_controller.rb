module Users
  class SessionsController < Devise::SessionsController
    include SignInThrottle

    private

    def throttled(window)
      response.headers['Retry-After'] = window.to_i.to_s

      redirect_to new_user_session_path, alert: I18n.t('devise.failure.throttled')
    end
  end
end
