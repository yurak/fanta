RSpec.describe Lineups::Upcoming do
  subject(:entries) { described_class.call(user) }

  let(:user) { create(:user) }
  let(:league) { create(:active_league) }
  let(:team) { create(:team, user: user, league: league) }

  def open_tour(league, deadline: Time.zone.local(2026, 12, 30, 12))
    create(:set_lineup_tour, league: league, tournament_round: create(:tournament_round, deadline: deadline))
  end

  def open_tour_with_lineup
    league = create(:active_league)
    team = create(:team, user: user, league: league)
    lineup = create(:lineup, team: team, tour: open_tour(league))
    create_list(:match_player, 2, :with_real_position, lineup: lineup)
  end

  def count_queries
    queries = 0
    counter = ->(*, payload) { queries += 1 unless payload[:name] == 'SCHEMA' || payload[:cached] }
    ActiveSupport::Notifications.subscribed(counter, 'sql.active_record') do
      described_class.call(User.find(user.id)).each do |entry|
        entry.league.division_with_name
        entry.lineup.team_module.name
        entry.lineup.match_players.each { |mp| [mp.player.full_name, mp.round_player.related_club&.name] }
      end
    end
    queries
  end

  it "returns the lineup of the user's team" do
    tour = open_tour(team.league)
    lineup = create(:lineup, team: team, tour: tour)

    expect(entries.map(&:to_a)).to eq([[league, tour, team, lineup]])
  end

  it 'returns an entry without a lineup when the team has not set one' do
    tour = open_tour(team.league)

    expect(entries.map(&:to_a)).to eq([[league, tour, team, nil]])
  end

  %i[inactive locked postponed closed].each do |status|
    it "skips a tour that is #{status}" do
      create(:lineup, team: team, tour: create(:tour, league: league, status: status))

      expect(entries).to eq([])
    end
  end

  it 'skips an archived league' do
    archived_team = create(:team, user: user, league: create(:archived_league))
    open_tour(archived_team.league)

    expect(entries).to eq([])
  end

  context 'when a rival has set a lineup for the same tour' do
    before { create(:lineup, team: create(:team, :with_user, league: league), tour: open_tour(team.league)) }

    it 'does not return it' do
      expect(entries.map { |entry| [entry.team, entry.lineup] }).to eq([[team, nil]])
    end

    it 'does not return it to an admin either' do
      user.admin!

      expect(entries.map { |entry| [entry.team, entry.lineup] }).to eq([[team, nil]])
    end
  end

  it 'orders by deadline and puts a round without one last' do
    deadlines = [nil, Time.zone.local(2027, 1, 5), Time.zone.local(2026, 12, 30)]
    deadlines.each do |deadline|
      open_tour(create(:team, user: user, league: create(:active_league)).league, deadline: deadline)
    end

    expect(entries.map { |entry| entry.tour.tournament_round.deadline }).to eq(deadlines.reverse)
  end

  it 'does not query per league' do
    open_tour_with_lineup
    single = count_queries
    2.times { open_tour_with_lineup }

    expect(count_queries).to eq(single)
  end
end
