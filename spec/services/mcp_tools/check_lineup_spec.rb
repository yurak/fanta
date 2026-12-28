# rubocop:disable RSpec/MultipleMemoizedHelpers
RSpec.describe McpTools::CheckLineup do
  subject(:response) { described_class.call(server_context: { user: user }, **arguments) }

  let(:user) { create(:user, time_zone: 'Kyiv') }
  let(:team) { create(:team, user: user, league: create(:active_league), human_name: 'Dynamo') }
  let(:tour) { create(:set_lineup_tour, league: team.league) }
  let(:club) { create(:club, name: 'Milan') }
  # slots of 3-4-3: Por, Dc, Dc, Dc, E, E, M/C, C, W/A, W/A, A/Pc; the left back costs a malus as a Dc
  let(:starters) { %i[por ds dc dc e e m c w_a w_a pc].map.with_index(1) { |position, i| squad_player(position, "Starter#{i}") } }
  let(:reserves) { %i[c por c c c c c c c].map.with_index(1) { |position, i| squad_player(position, "Reserve#{i}") } }
  let(:main) { starters.map(&:id) }
  let(:bench) { reserves.map(&:id) }
  let(:arguments) { { team_id: team.id, tour_id: tour.id, module: '3-4-3', main: main, bench: bench } }
  let(:text) { response.content.first[:text] }
  let(:code) { Lineups::Draft.new(user, **McpTools::DraftSchema.attributes(arguments)).code }

  def squad_player(position, name)
    create(:player, :"with_pos_#{position}", first_name: 'Mike', name: name, club: club).tap { |p| team.players << p }
  end

  describe 'a lineup that passes' do
    let(:expected_text) do
      <<~TEXT.strip
        #{McpTools::DraftText.team_line(team, tour, user)}
        Module: 3-4-3
        Main:
        - 1 GK Mike Starter1 (Milan)
        - 2 CB Mike Starter2 (Milan) | malus 1.5
        - 3 CB Mike Starter3 (Milan)
        - 4 CB Mike Starter4 (Milan)
        - 5 WB Mike Starter5 (Milan)
        - 6 WB Mike Starter6 (Milan)
        - 7 DM/CM Mike Starter7 (Milan)
        - 8 CM Mike Starter8 (Milan)
        - 9 W/FW Mike Starter9 (Milan)
        - 10 W/FW Mike Starter10 (Milan)
        - 11 FW/ST Mike Starter11 (Milan)
        Bench:
        #{(1..9).map { |i| "#{i}. Mike Reserve#{i} (Milan)" }.join("\n")}
        Warnings:
        - The first bench player is not a goalkeeper.
        Injuries and suspensions are not known here: look up current team news before proposing a lineup, or tell the user to check them.
        #{McpTools::SetLineup::TURNED_OFF}
        Nothing is saved yet. Show this lineup to the user and save it only after they agree.
        code: #{code}
      TEXT
    end

    it 'prints the lineup and the code', :aggregate_failures do
      expect(response).not_to be_error
      expect(text).to eq(expected_text)
    end

    it 'leaves out the warnings when there are none', :aggregate_failures do
      reserves.rotate!

      expect(text).not_to include('Warnings:')
      expect(text).to include("1. Mike Reserve2 (Milan)\n")
    end

    it 'says that changing lineups is turned off, before asking to agree' do
      expect(text).to include("#{McpTools::DraftText::INJURIES}\n#{McpTools::SetLineup::TURNED_OFF}\nNothing is saved")
    end

    context 'when changing lineups is allowed' do
      let(:user) do
        create(:user, :with_mcp, time_zone: 'Kyiv').tap { |u| u.user_profile.update!(mcp_write_enabled: true) }
      end

      it 'says nothing about it' do
        expect(text).to include("#{McpTools::DraftText::INJURIES}\nNothing is saved")
      end
    end

    it 'saves nothing' do
      expect { response }.not_to change(Lineup, :count)
    end
  end

  describe 'a lineup that fails' do
    let(:bench) { reserves.first(8).map(&:id) }
    let(:main) { starters.first(10).map(&:id) }

    it 'lists all the errors and gives no code', :aggregate_failures do
      expect(response).to be_error
      expect(text).to eq("The main squad needs 11 players, got 10.\nThe bench needs 9 players, got 8.")
    end
  end

  it 'refuses a tour that is not open', :aggregate_failures do
    tour.locked!

    expect(response).to be_error
    expect(text).to eq("Tour #{tour.id} is closed for lineups.")
  end

  it 'is declared read-only and idempotent' do
    expect(described_class.to_h).to include(
      name: 'check_lineup', annotations: include(readOnlyHint: true, destructiveHint: false, idempotentHint: true)
    )
  end
end
# rubocop:enable RSpec/MultipleMemoizedHelpers
