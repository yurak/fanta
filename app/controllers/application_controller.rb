class ApplicationController < ActionController::Base
  before_action :authenticate_user!
  before_action :setup_user
  before_action :preload_nav_teams
  around_action :switch_locale

  rescue_from ActiveRecord::RecordNotFound, with: :not_found
  rescue_from ActionController::InvalidAuthenticityToken, with: :session_expired

  private

  def log_rejected(reason, **context)
    fields = context.compact.map { |key, value| "#{key}=#{value}" }.join(' ')
    Rails.logger.warn(
      "[rejected] action=#{controller_name}##{action_name} reason=#{reason} user=#{current_user&.id} #{fields}".squish
    )
  end

  def session_expired
    redirect_back_or_to(root_path, alert: t('errors.session_expired'))
  end

  def not_found
    render file: Rails.public_path.join('404.html'), status: :not_found, layout: false
  end

  def switch_locale(&)
    locale = current_user&.locale&.to_sym || params[:locale] || session[:locale] || I18n.default_locale
    locale = I18n.default_locale if I18n.available_locales.exclude?(locale.to_sym)
    session[:locale] = locale
    I18n.with_locale(locale, &)
  end

  def after_sign_in_path_for(resource)
    stored_location_for(resource) || leagues_path
  end

  def preload_nav_teams
    return unless current_user && request.format.html?

    ActiveRecord::Associations::Preloader.new(
      records: [current_user],
      associations: { teams: { league: [:tournament, :division, :season, :results, :teams,
                                        { tours: :tournament_round }] } }
    ).call
  end

  def setup_user
    return if !current_user || current_user.configured?

    if current_user.initial?
      redirect_to_new_name
    elsif current_user.named?
      redirect_to_new_avatar
    else
      redirect_to_site_config
    end
  end

  def redirect_to_new_name
    redirect_to new_name_user_path(current_user) unless %w[new_name new_update].include?(params[:action])
  end

  def redirect_to_new_avatar
    redirect_to new_avatar_user_path(current_user) unless %w[new_avatar new_update].include?(params[:action])
  end

  def redirect_to_site_config
    redirect_to site_config_user_path(current_user) unless %w[site_config new_update].include?(params[:action])
  end
end
