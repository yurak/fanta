# rubocop:disable RSpec/MultipleMemoizedHelpers
RSpec.describe McpTools::LineupOptions do
  subject(:response) { call_tool }

  let(:user) { create(:user, time_zone: 'Kyiv') }
  let(:league) { create(:active_league, name: 'Serie A', division: create(:division, level: 'A', number: 1)) }
  let(:team) { create(:team, user: user, league: league, human_name: 'Dynamo') }
  let(:tournament_round) { create(:tournament_round, deadline: Time.utc(2026, 12, 30, 12, 30)) }
  let(:tour) { create(:set_lineup_tour, number: 14, league: team.league, tournament_round: tournament_round) }
  let(:milan) { create(:club, name: 'Milan') }
  let(:inter) { create(:club, name: 'Inter') }
  let(:injuries) do
    'Injuries and suspensions are not known here: look up current team news before proposing a lineup, ' \
      'or tell the user to check them.'
  end
  let(:text) { response.content.first[:text] }

  def call_tool(team_id: team.id, tour_id: tour.id)
    described_class.call(server_context: { user: user }, team_id: team_id, tour_id: tour_id)
  end

  def squad_player(position, first_name, name, club:)
    create(:player, :"with_pos_#{position}", first_name: first_name, name: name, club: club).tap { |p| team.players << p }
  end

  def play(host, guest)
    create(:tournament_match, tournament_round: tournament_round, host_club: host, guest_club: guest)
  end

  def query_count
    count = 0
    counter = ->(*, payload) { count += 1 unless %w[SCHEMA TRANSACTION].include?(payload[:name]) }
    ActiveSupport::Notifications.subscribed(counter, 'sql.active_record') { call_tool }
    count
  end

  describe 'a small squad' do
    let!(:leao) { squad_player(:w_a, 'Rafael', 'Leao', club: create(:club, name: 'Roma')) }
    let!(:bastoni) { squad_player(:ds, 'Alessandro', 'Bastoni', club: inter) }
    let!(:maignan) { squad_player(:por, 'Mike', 'Maignan', club: milan) }
    let(:without_modules) { text.sub(/(?<=Modules:\n).*(?=Squad:)/m, "...\n") }
    let(:expected_text) do
      <<~TEXT.strip
        Team: Dynamo (team_id #{team.id}) | tour_id #{tour.id} | Serie A (A1) | round 14 | deadline 2026-12-30 14:30 (Europe/Kyiv)
        Main: 11 players in slot order. Bench: 9 players in substitution order, a goalkeeper first.
        Modules:
        ...
        Squad:
        #{maignan.id} | Mike Maignan | GK | Milan | vs Inter (home)
        #{bastoni.id} | Alessandro Bastoni | LB | Inter | vs Milan (away)
        #{leao.id} | Rafael Leao | W/FW | Roma | no match
        The squad has 3 players, 20 are needed: a lineup cannot be set.
        #{injuries}
      TEXT
    end

    before { play(milan, inter) }

    it 'shows the team, the squad and the opponents' do
      expect(without_modules).to eq(expected_text)
    end

    it 'lists every module with its slots', :aggregate_failures do
      expect(text).to include("\n4-3-3: 1 GK, 2 RB, 3 CB, 4 CB, 5 LB, 6 DM, 7 DM/CM, 8 CM, 9 W/FW, 10 W/FW, 11 FW/ST\n")
      expect(text[/(?<=Modules:\n).*(?=Squad:)/m].lines.size).to eq(TeamModule.count)
    end

    it 'uses the Italian position names when the user prefers them' do
      user.update!(ital_pos_naming: true)

      expect(text).to include('1 Por, 2 Dd', '| Mike Maignan | Por |', '| Rafael Leao | W/A |')
    end

    it 'shows both matches of a club' do
      play(create(:club, name: 'Lazio'), milan)

      expect(text).to include('| Milan | vs Inter (home), vs Lazio (away)')
    end

    it 'lists a repeated player once' do
      team.players << maignan

      expect(text.scan('Mike Maignan').size).to eq(1)
    end

    it 'sizes the bench by the squad in an expanded tour', :aggregate_failures do
      tour.expanded!
      create_list(:player_team, 10, team: team)

      expect(text).to include('Bench: 2 players in substitution order')
      expect(text).not_to include('a lineup cannot be set')
    end
  end

  describe 'database access' do
    def add_players(number)
      number.times do
        club = create(:club)
        team.players << create(:player, :with_pos_c, club: club)
        play(club, create(:club))
      end
    end

    it 'does not grow with the squad' do
      add_players(20)
      call_tool # the user and the team memoise their own records on the first call
      expect { add_players(6) }.not_to(change { query_count })
    end
  end

  describe 'refusals' do
    it 'refuses a foreign team', :aggregate_failures do
      foreign = create(:team, :with_user, league: league)
      refused = call_tool(team_id: foreign.id)

      expect(refused).to be_error
      expect(refused.content.first[:text]).to eq("Team #{foreign.id} was not found among your teams.")
    end

    it 'refuses a tour that is not open', :aggregate_failures do
      tour.locked!

      expect(response).to be_error
      expect(text).to eq("Tour #{tour.id} is closed for lineups.")
    end
  end

  it 'is declared read-only and idempotent' do
    expect(described_class.to_h).to include(
      name: 'lineup_options', annotations: include(readOnlyHint: true, destructiveHint: false, idempotentHint: true)
    )
  end
end
# rubocop:enable RSpec/MultipleMemoizedHelpers
