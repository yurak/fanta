class McpTokensController < ApplicationController
  before_action :require_mcp_access!, only: %i[create update]

  def create
    token = current_user.regenerate_mcp_token!

    response.headers['Cache-Control'] = 'no-store'
    render json: { token: token, url: endpoint_url, command: connect_command(token) }
  end

  def update
    current_user.user_profile.update!(mcp_write_enabled: write_enabled_param)

    redirect_to user_path(current_user)
  end

  def destroy
    current_user.revoke_mcp_token!

    redirect_to user_path(current_user)
  end

  private

  def require_mcp_access!
    head :forbidden unless current_user.mcp_enabled?
  end

  def write_enabled_param
    ActiveModel::Type::Boolean.new.cast(params.permit(:write_enabled)[:write_enabled]) || false
  end

  def endpoint_url
    mcp_url(**Rails.application.routes.default_url_options.slice(:host, :protocol))
  end

  def connect_command(token)
    "claude mcp add --scope user --transport http #{McpController::SERVER_NAME} #{endpoint_url} " \
      "--header \"Authorization: Bearer #{token}\""
  end
end
