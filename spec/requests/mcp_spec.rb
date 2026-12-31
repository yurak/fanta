RSpec.describe 'Mcp' do
  let(:user) { create(:user, :with_mcp) }
  let(:token) { user.regenerate_mcp_token! }
  let(:headers) do
    { 'Authorization' => "Bearer #{token}", 'Accept' => 'application/json, text/event-stream', 'Content-Type' => 'application/json' }
  end

  before { host! 'localhost:3000' }

  def rpc(method, params = {}, path: '/mcp', headers: self.headers)
    post path, params: { jsonrpc: '2.0', id: 1, method: method, params: params }.to_json, headers: headers
  end

  def result
    response.parsed_body['result']
  end

  describe 'authentication' do
    it 'rejects a request without a token', :aggregate_failures do
      rpc('tools/list', headers: headers.except('Authorization'))

      expect(response).to have_http_status(:unauthorized)
      expect(response.headers['WWW-Authenticate']).to start_with('Bearer')
    end

    it 'rejects a wrong token' do
      rpc('tools/list', headers: headers.merge('Authorization' => 'Bearer wrong'))

      expect(response).to have_http_status(:unauthorized)
    end

    it 'does not accept the token in the query string' do
      rpc('tools/list', path: "/mcp?token=#{token}&access_token=#{token}", headers: headers.except('Authorization'))

      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe 'access' do
    it 'refuses a valid token once access is switched off' do
      user.user_profile.update!(mcp_enabled: false)
      rpc('tools/list')

      expect(response).to have_http_status(:forbidden)
    end

    it 'refuses a manager without a profile' do
      user.user_profile.destroy!
      rpc('tools/list')

      expect(response).to have_http_status(:forbidden)
    end

    it 'accepts the same token when access is switched back on' do
      user.user_profile.update!(mcp_enabled: false)
      token
      user.user_profile.update!(mcp_enabled: true)
      rpc('tools/list')

      expect(response).to have_http_status(:ok)
    end
  end

  describe 'protocol' do
    it 'introduces itself on initialize', :aggregate_failures do
      rpc('initialize', { protocolVersion: '2025-06-18', capabilities: {}, clientInfo: { name: 'spec', version: '1' } })

      expect(response).to have_http_status(:ok)
      expect(result['serverInfo']['name']).to eq('mantrafootball')
    end

    it 'offers four tools, and only set_lineup writes', :aggregate_failures do
      rpc('tools/list')

      expect(result['tools'].pluck('name')).to eq(%w[my_lineups lineup_options check_lineup set_lineup])
      expect(result['tools'].map { |tool| tool['annotations']['readOnlyHint'] }).to eq([true, true, true, false])
    end

    it 'tells the client how to set a lineup on initialize' do
      rpc('initialize', { protocolVersion: '2025-06-18', capabilities: {}, clientInfo: { name: 'spec', version: '1' } })

      expect(result['instructions']).to include('my_lineups', 'lineup_options', 'check_lineup', 'set_lineup', 'never names',
                                                'injuries and suspensions', 'explicit agreement', 'run check_lineup again')
    end

    # A transport that lives for one request has no stream to push notifications on.
    it 'does not serve subscriptions' do
      meta = { 'io.modelcontextprotocol/protocolVersion' => '2026-07-28', 'io.modelcontextprotocol/clientCapabilities' => {},
               'io.modelcontextprotocol/clientInfo' => { name: 'spec', version: '1' } }
      rpc('subscriptions/listen', { notifications: { toolsListChanged: true }, _meta: meta },
          headers: headers.merge('MCP-Protocol-Version' => '2026-07-28', 'Mcp-Method' => 'subscriptions/listen'))

      expect(response).to have_http_status(:not_found)
    end

    it 'answers GET with a client error' do
      get '/mcp', headers: headers

      expect(response).to have_http_status(:method_not_allowed)
    end

    it 'answers malformed JSON with a client error' do
      post '/mcp', params: '{"jsonrpc":', headers: headers

      expect(response).to have_http_status(:bad_request)
    end

    it "accepts the environment's own host" do
      allow(Rails.application.routes).to receive(:default_url_options)
        .and_return({ host: 'mantrafootball.org', protocol: 'https' })
      host! 'mantrafootball.org'
      rpc('tools/list')

      expect(response).to have_http_status(:ok)
    end

    it 'rejects a foreign host' do
      host! 'evil.example'
      rpc('tools/list')

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe 'my_lineups' do
    let(:league) { create(:active_league) }
    let(:tour) { create(:set_lineup_tour, league: league) }

    def lineup_with(name, owner)
      lineup = create(:lineup, tour: tour, team: create(:team, league: league, user: owner))
      create(:match_player, lineup: lineup, round_player: create(:round_player, player: create(:player, name: name)))
    end

    it "returns the user's own lineup and not the rival's", :aggregate_failures do
      lineup_with('Maignan', user)
      lineup_with('Szczesny', create(:user))
      rpc('tools/call', { name: 'my_lineups', arguments: {} })

      expect(result['content'].first['text']).to include('Maignan')
      expect(response.body).not_to include('Szczesny')
    end

    it 'reports an unexpected failure and answers with an error', :aggregate_failures do
      allow(Lineups::Upcoming).to receive(:call).and_raise(StandardError, 'secret detail')
      allow(Rollbar).to receive(:error)
      rpc('tools/call', { name: 'my_lineups', arguments: {} })

      expect(Rollbar).to have_received(:error)
      expect(response.body).not_to include('secret detail')
    end
  end

  describe "another manager's team" do
    let(:tour) { create(:set_lineup_tour, league: create(:active_league)) }
    let(:foreign) { create(:team, :with_user, league: tour.league) }
    let(:ids) { { team_id: foreign.id, tour_id: tour.id } }
    let(:refusal) { "Team #{foreign.id} was not found among your teams." }

    before { foreign.players << create(:player, name: 'Szczesny') }

    def call_tool(name, arguments)
      rpc('tools/call', { name: name, arguments: arguments })
    end

    it 'is refused by lineup_options without a player name', :aggregate_failures do
      call_tool('lineup_options', ids)

      expect(result).to include('isError' => true, 'content' => [{ 'type' => 'text', 'text' => refusal }])
      expect(response.body).not_to include('Szczesny')
    end

    it 'is refused by check_lineup without a player name', :aggregate_failures do
      call_tool('check_lineup', ids.merge(module: '3-4-3', main: foreign.player_ids * 11, bench: foreign.player_ids))

      expect(result).to include('isError' => true, 'content' => [{ 'type' => 'text', 'text' => refusal }])
      expect(response.body).not_to include('Szczesny')
    end
  end

  describe 'set_lineup' do
    let(:team) { create(:team, user: user, league: create(:active_league)) }
    let(:tour) { create(:set_lineup_tour, league: team.league) }
    let(:players) do
      %i[por dc dc dc e e m c w_a w_a pc por c c c c c c c c].map do |position|
        create(:player, :"with_pos_#{position}").tap { |player| team.players << player }
      end
    end
    let(:squad) do
      { team_id: team.id, tour_id: tour.id, module: '3-4-3', main: players.first(11).map(&:id), bench: players.drop(11).map(&:id) }
    end

    before { user.user_profile.update!(mcp_write_enabled: true) }

    def call_tool(name, arguments)
      rpc('tools/call', { name: name, arguments: arguments })
    end

    def reply
      result['content'].first['text']
    end

    def checked_code
      call_tool('check_lineup', squad)
      reply[/^code: (\h+)$/, 1]
    end

    def saved_state
      [Lineup.order(:id).map(&:attributes), MatchPlayer.order(:id).ids]
    end

    def save_and_read(arguments)
      call_tool('set_lineup', arguments)
      saved_state
    end

    def changed
      'The lineup or its players changed since the check. Run check_lineup again.'
    end

    it 'saves the checked lineup', :aggregate_failures do
      call_tool('set_lineup', squad.merge(code: checked_code))

      expect(result['isError']).to be(false)
      expect(reply).to start_with("Saved.\n")
      expect(Lineup.where(team: team, tour: tour).count).to eq(1)
    end

    it 'refuses the same code a second time and keeps the saved lineup', :aggregate_failures do
      arguments = squad.merge(code: checked_code)
      saved = save_and_read(arguments)
      call_tool('set_lineup', arguments)

      expect(result).to include('isError' => true, 'content' => [{ 'type' => 'text', 'text' => changed }])
      expect(saved_state).to eq(saved)
    end

    it 'answers a missing code with a tool error', :aggregate_failures do
      call_tool('set_lineup', squad)

      expect(result).to include('isError' => true)
      expect(reply).to eq('Missing required arguments: code')
      expect(Lineup.count).to eq(0)
    end

    it 'ignores an unknown argument', :aggregate_failures do
      call_tool('set_lineup', squad.merge(code: checked_code, captain: players.first.id))

      expect(result['isError']).to be(false)
      expect(Lineup.count).to eq(1)
    end
  end
end
