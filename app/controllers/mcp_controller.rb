class McpController < ActionController::API
  SERVER_NAME = 'mantrafootball'.freeze
  TOOLS = [McpTools::MyLineups, McpTools::LineupOptions, McpTools::CheckLineup, McpTools::SetLineup].freeze
  INSTRUCTIONS = <<~TEXT.squish.freeze
    To set a lineup: call my_lineups, then lineup_options, then check_lineup, show its result to the user, wait for
    their agreement and call set_lineup with the same arguments and the code. Pass ids, never names. Look up current
    injuries and suspensions before proposing a lineup. Never call set_lineup without the user's explicit agreement
    to the lineup shown by check_lineup. If the save is refused, run check_lineup again and show the result again.
  TEXT

  before_action :authenticate_token!
  before_action :require_mcp_access!

  def handle
    code, headers, body = transport.handle_request(request)

    response.headers.merge!(headers)
    self.status = code
    self.response_body = body
  end

  def current_user
    return @current_user if defined?(@current_user)

    @current_user = User.for_mcp_token(request.authorization.to_s[/\ABearer (\S+)\z/i, 1])
  end

  private

  def authenticate_token!
    return if current_user

    response.headers['WWW-Authenticate'] = 'Bearer realm="mcp"'
    head :unauthorized
  end

  def require_mcp_access!
    head :forbidden unless current_user.mcp_enabled?
  end

  def transport
    MCP::Server::Transports::StreamableHTTPTransport.new(
      server, stateless: true, enable_json_response: true, serve_subscriptions_listen: false,
              allowed_hosts: [Rails.application.routes.default_url_options[:host]].compact
    )
  end

  def server
    MCP::Server.new(
      name: SERVER_NAME, version: Fanta::Release.version || MCP::Server::DEFAULT_VERSION, tools: TOOLS,
      instructions: INSTRUCTIONS, server_context: { user: current_user }, configuration: configuration
    )
  end

  def configuration
    user_id = current_user.id
    MCP::Configuration.new(exception_reporter: ->(error, _context) { Rollbar.error(error, user_id: user_id) })
  end
end
