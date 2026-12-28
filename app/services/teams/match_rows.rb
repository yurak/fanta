module Teams
  class MatchRows < ApplicationService
    Row = Struct.new(:match, :tour, :opponent, :home, :score, :opponent_score,
                     :goals, :opponent_goals, :result, keyword_init: true)

    def initialize(team, league_id = nil)
      @team = team
      @league_id = league_id.presence || team.league_id
    end

    def call
      return [] if league_id.nil?

      matches.map { |match| row(match) }
    end

    private

    attr_reader :team, :league_id

    def matches
      @matches ||= Match.by_team(team.id).by_league(league_id)
                        .references(:tours)
                        .includes(tour: :tournament_round, host: [], guest: [])
                        .to_a
                        .sort_by { |match| match.tour.number }
    end

    def row(match)
      home = match.host_id == team.id
      opponent = home ? match.guest : match.host
      mine = side(match, team.id)
      theirs = side(match, opponent.id)

      Row.new(
        match: match, tour: match.tour, opponent: opponent, home: home,
        score: mine[:score], opponent_score: theirs[:score],
        goals: mine[:goals], opponent_goals: theirs[:goals],
        result: result(match.tour, mine[:goals], theirs[:goals])
      )
    end

    def side(match, team_id)
      return { score: nil, goals: nil } unless match.tour.deadlined?

      lineup = lineups[[match.tour_id, team_id]]

      { score: lineup&.total_score.to_f, goals: lineup&.goals.to_i }
    end

    def result(tour, mine, theirs)
      return unless tour.closed?
      return 'W' if mine > theirs
      return 'L' if mine < theirs

      'D'
    end

    def lineups
      @lineups ||= Lineup.where(tour_id: deadlined_tour_ids)
                         .where(team_id: matches.flat_map { |m| [m.host_id, m.guest_id] }.uniq)
                         .index_by { |lineup| [lineup.tour_id, lineup.team_id] }
    end

    def deadlined_tour_ids
      matches.select { |match| match.tour.deadlined? }.map(&:tour_id)
    end
  end
end
