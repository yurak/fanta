# rubocop:disable RSpec/MultipleMemoizedHelpers
RSpec.describe McpTools::SetLineup do
  subject(:response) { call_tool }

  let(:user) { create(:user, :with_mcp, time_zone: 'Kyiv').tap { |u| u.user_profile.update!(mcp_write_enabled: true) } }
  let(:team) { create(:team, user: user, league: create(:active_league), human_name: 'Dynamo') }
  let(:tour) { create(:set_lineup_tour, league: team.league) }
  let(:club) { create(:club, name: 'Milan') }
  let(:starters) { %i[por dc dc dc e e m c w_a w_a pc].map.with_index(1) { |position, i| squad_player(position, "Starter#{i}") } }
  let(:reserves) { %i[por c c c c c c c c].map.with_index(1) { |position, i| squad_player(position, "Reserve#{i}") } }
  let(:arguments) do
    { team_id: team.id, tour_id: tour.id, module: '3-4-3', main: starters.map(&:id), bench: reserves.map(&:id) }
  end
  let(:code) { Lineups::Draft.new(user, **McpTools::DraftSchema.attributes(arguments)).code }
  let(:text) { response.content.first[:text] }

  def squad_player(position, name)
    create(:player, :"with_pos_#{position}", first_name: 'Mike', name: name, club: club).tap { |p| team.players << p }
  end

  def call_tool(sent_code = code)
    described_class.call(server_context: { user: user }, code: sent_code, **arguments)
  end

  describe 'a saved lineup' do
    let(:expected_text) do
      [
        'Saved.',
        McpTools::DraftText.team_line(team, tour, user),
        'Module: 3-4-3',
        'Main:',
        *['GK', 'CB', 'CB', 'CB', 'WB', 'WB', 'DM/CM', 'CM', 'W/FW', 'W/FW', 'FW/ST']
          .map.with_index(1) { |label, i| "- #{i} #{label} Mike Starter#{i} (Milan)" },
        'Bench:',
        *(1..9).map { |i| "#{i}. Mike Reserve#{i} (Milan)" }
      ].join("\n")
    end

    it 'prints what was saved, without warnings or a code', :aggregate_failures do
      expect(response).not_to be_error
      expect(text).to eq(expected_text)
    end

    it 'saves the lineup' do
      expect { response }.to change(Lineup, :count).by(1)
    end

    it 'logs one line of ids' do
      allow(Rails.logger).to receive(:info)
      response
      lineup = Lineup.find_by!(team: team, tour: tour)

      expect(Rails.logger).to have_received(:info)
        .with("[mcp] lineup saved user=#{user.id} team=#{team.id} tour=#{tour.id} lineup=#{lineup.id}").once
    end
  end

  describe 'refusals' do
    before { allow(Rails.logger).to receive(:info) }

    def refused(sent_code = code)
      count = Lineup.count
      reply = call_tool(sent_code)

      [reply.error?, reply.content.first[:text], Lineup.count - count]
    end

    def turned_off
      [true, 'Changing lineups is turned off. The manager can allow it in the profile, section "Claude".', 0]
    end

    it 'is refused while the switch is off, before a draft is built', :aggregate_failures do
      user.user_profile.update!(mcp_write_enabled: false)
      code
      allow(Lineups::Draft).to receive(:new).and_call_original

      expect(refused).to eq(turned_off)
      expect(Lineups::Draft).not_to have_received(:new)
    end

    it 'is refused once admin access is taken away' do
      user.user_profile.update!(mcp_enabled: false)

      expect(refused).to eq(turned_off)
    end

    it 'is refused with a wrong code and logs nothing', :aggregate_failures do
      expect(refused('000000000000'))
        .to eq([true, 'The lineup or its players changed since the check. Run check_lineup again.', 0])
      expect(Rails.logger).not_to have_received(:info).with(a_string_starting_with('[mcp]'))
    end

    it "is refused for another manager's team" do
      arguments[:team_id] = create(:team, :with_user, league: tour.league).id

      expect(refused).to eq([true, "Team #{arguments[:team_id]} was not found among your teams.", 0])
    end

    it 'is refused for a locked tour' do
      code
      tour.locked!

      expect(refused).to eq([true, "Tour #{tour.id} is closed for lineups.", 0])
    end
  end

  it 'is declared as a destructive write' do
    expect(described_class.to_h).to include(
      name: 'set_lineup',
      annotations: { readOnlyHint: false, destructiveHint: true, idempotentHint: false, openWorldHint: false }
    )
  end

  it 'requires the draft fields and the code' do
    expect(described_class.to_h[:inputSchema][:required].map(&:to_s)).to eq(%w[team_id tour_id module main bench code])
  end
end
# rubocop:enable RSpec/MultipleMemoizedHelpers
