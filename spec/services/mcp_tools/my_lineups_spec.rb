RSpec.describe McpTools::MyLineups do
  subject(:text) { described_class.call(server_context: { user: user }).content.first[:text] }

  let(:user) { create(:user, time_zone: 'Kyiv') }
  let(:league) { create(:active_league, name: 'Serie A', division: create(:division, level: 'A', number: 1)) }
  let(:team) { create(:team, user: user, league: league, human_name: 'Dynamo') }
  let(:deadline) { Time.utc(2026, 12, 30, 12, 30) }
  let(:tour) do
    create(:set_lineup_tour, number: 14, league: team.league, tournament_round: create(:tournament_round, deadline: deadline))
  end

  def add_player(lineup, first_name, name, club:, **)
    player = create(:player, first_name: first_name, name: name, club: club)
    create(:match_player, lineup: lineup, round_player: create(:round_player, player: player, club: club), **)
  end

  context 'without open tours' do
    it 'says so' do
      expect(text).to eq('No tours are open for lineups right now.')
    end
  end

  context 'when the lineup is not set' do
    before { tour }

    it 'marks the team' do
      expect(text).to eq(<<~TEXT.strip)
        Serie A (A1) | round 14 | deadline 2026-12-30 14:30 (Europe/Kyiv)
        Team: Dynamo (team_id #{team.id}, tour_id #{tour.id})
        LINEUP NOT SET
      TEXT
    end

    it 'survives a round without a deadline' do
      tour.tournament_round.update!(deadline: nil)

      expect(text).to include('Serie A (A1) | round 14 | deadline not set')
    end
  end

  context 'with a lineup' do
    let(:lineup) do
      create(:lineup, team: team, tour: tour, team_module: TeamModule.find_or_create_by!(name: '3-4-3'),
                      last_edited_at: Time.utc(2026, 12, 27, 19, 10))
    end

    let(:expected_text) do
      <<~TEXT.strip
        Serie A (A1) | round 14 | deadline 2026-12-30 14:30 (Europe/Kyiv)
        Team: Dynamo (team_id #{team.id}, tour_id #{tour.id})
        Module: 3-4-3 | last edited 2026-12-27 21:10
        Main:
        - GK Mike Maignan (Milan)
        - W/FW Rafael Leao (Milan)
        Bench:
        1. Davide Bartesaghi (Milan)
      TEXT
    end

    before do
      club = create(:club, name: 'Milan')
      add_player(lineup, 'Davide', 'Bartesaghi', club: club)
      add_player(lineup, 'Mike', 'Maignan', club: club, real_position: 'Por')
      add_player(lineup, 'Rafael', 'Leao', club: club, real_position: 'W/A')
      add_player(lineup, 'Left', 'Out', club: club, subs_status: :not_in_squad)
    end

    it 'lists the module, the main squad and the bench' do
      expect(text).to eq(expected_text)
    end

    it 'uses the Italian position names when the user prefers them' do
      user.update!(ital_pos_naming: true)

      expect(text).to include('- Por Mike Maignan (Milan)', '- W/A Rafael Leao (Milan)')
    end
  end

  # Reading a fanta lineup works, so the entry stays; only setting one is refused further down the
  # flow, and the note is what stops Claude spending a round trip to find that out.
  context 'when the league is a fanta one' do
    let(:league) { create(:active_league, :fanta_league, name: 'Euro', division: create(:division, level: 'A', number: 1)) }
    let(:tour) do
      create(:set_lineup_tour, number: 14, league: team.league,
                               tournament_round: create(:tournament_round, deadline: deadline, tournament: league.tournament))
    end

    before { tour }

    it 'says the lineup is set on the site' do
      expect(text).to include('Fanta league: this lineup can be read here but changed only on the site.')
    end
  end

  context 'when the league is a mantra one' do
    before { tour }

    it 'says nothing about the site' do
      expect(text).not_to include('changed only on the site')
    end
  end

  it 'is declared read-only' do
    expect(described_class.to_h).to include(
      name: 'my_lineups', title: 'My lineups',
      annotations: include(readOnlyHint: true, destructiveHint: false, openWorldHint: false)
    )
  end
end
