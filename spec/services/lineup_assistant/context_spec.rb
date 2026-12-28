RSpec.describe LineupAssistant::Context do
  subject(:context) { described_class.call(team, tour) }

  let(:league) { create(:active_league, tournament: tournament, season: season) }
  let(:team) { create(:team, :with_user, league: league) }
  let(:tournament_round) { round(10, deadline: 2.days.from_now) }
  let(:tour) { create(:set_lineup_tour, number: 4, league: league, tournament_round: tournament_round) }
  let(:club) { create(:club, tournament: tournament, name: 'Alpha') }
  let(:opponent) { create(:club, tournament: tournament, name: 'Beta') }
  let!(:player) { squad_player(team, Position::STRIKER, club: club, first_name: 'John', name: 'Doe') }

  def tournament
    Tournament.first
  end

  def season
    Season.last
  end

  def entry
    context[:players].find { |row| row[:id] == player.id }
  end

  def round(number, deadline:)
    create(:tournament_round, number: number, deadline: deadline, tournament: tournament, season: season)
  end

  def played(tournament_round, **attributes)
    create(:round_player, player: player, tournament_round: tournament_round, **attributes)
  end

  describe 'tour' do
    it 'has the number and the deadline of the round' do
      expect(context[:tour]).to eq(number: 4, deadline: tournament_round.deadline.iso8601)
    end

    it 'has the time the availability was checked' do
      match = create(:tournament_match, tournament_round: tournament_round, host_club: club, page_url: '/matches/x',
                                        absences_checked_at: 1.hour.ago)

      expect(context[:availability_checked_at]).to eq(match.absences_checked_at.iso8601)
    end

    it 'has no check time when the round was refreshed but no match page had the data' do
      tournament_round.update!(schedule_refreshed_at: 1.hour.ago)
      create(:tournament_match, tournament_round: tournament_round, host_club: club, page_url: '/matches/x')

      expect(context[:availability_checked_at]).to be_nil
    end
  end

  it 'does not name the fantasy opponent, whose name is user-chosen text' do
    create(:match, tour: tour, host: create(:team, league: league, human_name: 'Rivals'), guest: team)

    expect(context.to_json).not_to include('Rivals')
  end

  describe 'formations' do
    it 'lists every formation' do
      expect(context[:formations].pluck(:name)).to match_array(TeamModule.pluck(:name))
    end

    def slot_of(position)
      slot = TeamModule.order(:id).first.slots.find { |s| s.positions == [position] }

      context[:formations].first[:slots].find { |row| row[:number] == slot.number }
    end

    it 'lists the slots with their positions' do
      expect(slot_of(Position::CENTER_BACK)[:positions]).to eq([Position::CENTER_BACK])
    end

    it 'gives the malus of every position allowed in a slot' do
      expect(slot_of(Position::CENTER_BACK)[:allowed_positions])
        .to eq(Position::CENTER_BACK => 0.0, Position::RIGHT_BACK => Position::S_MALUS,
               Position::LEFT_BACK => Position::S_MALUS, Position::DEFENCE_MF => Position::M_MALUS)
    end
  end

  describe 'players' do
    it 'describes the player' do
      expect(entry).to include(id: player.id, name: 'John Doe', positions: [Position::STRIKER], club: 'Alpha')
    end

    it 'has the match of his club' do
      create(:tournament_match, tournament_round: tournament_round, host_club: opponent, guest_club: club,
                                date: 'JAN 16, 2027', time: '14:30')
      create(:standing, tournament: tournament, season: season, club: opponent, position: 3)

      expect(entry[:match]).to eq(opponent: 'Beta', venue: 'away', kickoff_utc: '2027-01-16T14:30:00+00:00',
                                  opponent_table_position: 3)
    end

    it 'has no match when his club does not play in the round' do
      expect(entry[:match]).to be_nil
    end

    it 'has a current absence' do
      create(:player_absence, player: player, kind: :suspension, expected_return: 'Soon')

      expect(entry[:absence]).to eq(kind: 'suspension', expected_return: 'Soon')
    end

    it 'ignores an absence in another tournament' do
      create(:player_absence, player: player, tournament: create(:tournament))

      expect(entry[:absence]).to be_nil
    end

    it 'ignores an outdated absence' do
      create(:player_absence, player: player, updated_at: 4.days.ago)

      expect(entry[:absence]).to be_nil
    end

    it 'has the last five earlier rounds he has a row in', :aggregate_failures do
      (3..9).each { |n| played(round(n, deadline: (20 - n).days.ago), score: 6, played_minutes: n, in_squad: true) }

      expect(entry[:last_rounds].pluck(:round)).to eq([5, 6, 7, 8, 9])
      expect(entry[:last_rounds].last).to eq(round: 9, minutes: 9, score: 6.0, in_squad: true)
    end

    it 'leaves out this round, later rounds, open rounds and other seasons' do
      played(tournament_round, score: 6)
      played(round(11, deadline: 1.day.ago), score: 6)
      played(round(9, deadline: 1.day.from_now), score: 6)
      played(other_season_round, score: 6)

      expect(entry[:last_rounds]).to eq([])
    end

    def other_season_round
      create(:tournament_round, number: 2, deadline: 1.year.ago, tournament: tournament,
                                season: create(:season, start_year: 2040, end_year: 2041))
    end

    it 'sums up the season with result scores' do
      played(round(3, deadline: 3.weeks.ago), score: 6, goals: 1)
      played(round(4, deadline: 2.weeks.ago), score: 7)
      played(round(5, deadline: 1.week.ago), score: 0)

      expect(entry[:season]).to eq(appearances: 2, average_score: 7.5)
    end

    it 'has no average without appearances' do
      expect(entry[:season]).to eq(appearances: 0, average_score: nil)
    end
  end

  describe 'current lineup' do
    it 'is nil when nothing is saved' do
      expect(context[:current_lineup]).to be_nil
    end

    def field(lineup, member, real_position: nil)
      round_player = create(:round_player, player: member, tournament_round: tournament_round)
      create(:match_player, lineup: lineup, round_player: round_player, real_position: real_position)
    end

    it 'has the formation and each starter once' do
      create(:player_position, player: player, position: Position.find_by!(name: Position::FORWARD))
      lineup = create(:lineup, team: team, tour: tour)
      field(lineup, player, real_position: Position::STRIKER)
      field(lineup, create(:player))

      expect(context[:current_lineup]).to eq(formation: lineup.team_module.name, starting_player_ids: [player.id])
    end
  end

  describe 'previous questions' do
    def question(minutes, **attributes)
      create(:assistant_question, team: team, tour: tour, question: "Question #{minutes}",
                                  reply: "Reply #{minutes}", status: :answered, created_at: minutes.minutes.ago,
                                  **attributes)
    end

    it 'keeps the last five answered ones of the tour, oldest first' do
      [6, 5, 4, 3, 2, 1].each { |minutes| question(minutes) }
      question(0, status: :failed)
      question(0, tour: create(:set_lineup_tour, league: league))

      expect(context[:previous_questions].pluck(:question)).to eq((1..5).map { |n| "Question #{n}" }.reverse)
    end

    it 'keep the proposed lineup for a follow-up about a position' do
      item = { 'slot' => 2, 'position' => 'Dd', 'player_id' => 7, 'malus' => 1.5 }
      question(1, formation: '4-3-3', lineup: [item], risks: ['Doe is tired'])

      expect(context[:previous_questions].sole).to include(formation: '4-3-3', lineup: [item], risks: ['Doe is tired'])
    end
  end

  it 'names the source of the scores', :aggregate_failures do
    expect(context[:data_sources]).to include(absences: 'FotMob match pages', minutes_and_scores: /\AFotMob/)

    tournament.sofascore!
    expect(described_class.call(team, Tour.find(tour.id))[:data_sources]).to include(minutes_and_scores: /\ASofaScore/)
  end

  it 'sends nothing about the manager' do
    expect(context.to_json).not_to include(team.user.email, team.user.name)
  end

  describe 'query count' do
    def queries_for(size, previous_round)
      squad = create(:team, league: league)
      size.times { add_history(squad, previous_round) }
      ids = [squad.id, tour.id]

      count_queries { described_class.call(Team.find(ids.first), Tour.find(ids.last)) }
    end

    def add_history(squad, previous_round)
      member = squad_player(squad, Position::STRIKER, club: create(:club, tournament: tournament))
      create(:player_absence, player: member)
      create(:tournament_match, tournament_round: tournament_round, host_club: member.club, guest_club: opponent)
      create(:round_player, player: member, tournament_round: previous_round, score: 6)
    end

    def count_queries(&)
      count = 0
      counter = ->(*, payload) { count += 1 unless %w[SCHEMA TRANSACTION].include?(payload[:name]) }
      ActiveSupport::Notifications.subscribed(counter, 'sql.active_record', &)
      count
    end

    it 'is the same for three and for ten players' do
      previous_round = round(9, deadline: 1.week.ago)

      expect(queries_for(10, previous_round)).to eq(queries_for(3, previous_round))
    end
  end
end
