class McpTokensController < ApplicationController
  def create
    token = current_user.regenerate_mcp_token!

    response.headers['Cache-Control'] = 'no-store'
    render json: { token: token, url: endpoint_url, command: connect_command(token) }
  end

  def destroy
    current_user.revoke_mcp_token!

    redirect_to user_path(current_user)
  end

  private

  def endpoint_url
    mcp_url(**Rails.application.routes.default_url_options.slice(:host, :protocol))
  end

  def connect_command(token)
    "claude mcp add --scope user --transport http #{McpController::SERVER_NAME} #{endpoint_url} " \
      "--header \"Authorization: Bearer #{token}\""
  end
end
