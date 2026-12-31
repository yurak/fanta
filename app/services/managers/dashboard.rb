module Managers
  class Dashboard < ApplicationService
    Row = Struct.new(
      :league, :team, :tours,
      :auction, :auction_state, :auction_deadline, :auction_month, :auction_round,
      keyword_init: true
    )

    TourEntry = Struct.new(
      :tour, :state, :deadline, :lineup_set,
      :match, :opponent, :my_lineup, :opponent_lineup, :my_played, :opponent_played,
      keyword_init: true
    )

    STATE_PRIORITY = { open: 0, in_play: 1, postponed: 1, upcoming: 2, finished: 3 }.freeze
    SORTS_LAST = Time.utc(9999).freeze
    RUNNING_AUCTION_STATES = %i[sales bids live].freeze

    def initialize(user)
      @user = user
    end

    def call
      rows
    end

    private

    attr_reader :user

    def rows
      @rows ||= teams.map { |team| build_row(team) }.sort_by { |row| sort_key(row) }
    end

    def teams
      @teams ||= user.teams
                     .where.not(league_id: nil)
                     .joins(:league)
                     .where(leagues: { status: :active })
                     .includes(league: [:tournament, :division, { tours: :tournament_round },
                                        { auctions: :auction_rounds }])
                     .to_a
    end

    def build_row(team)
      league = team.league

      Row.new(
        league: league, team: team,
        tours: league.active_tours.map { |tour| tour_entry(tour, team) },
        **auction_fields(league)
      )
    end

    def tour_entry(tour, team)
      match = matches_by_pair[[tour.id, team.id]]
      opponent = match && (match.host_id == team.id ? match.guest : match.host)
      my_lineup = lineups_by_pair[[tour.id, team.id]]
      opponent_lineup = opponent && lineups_by_pair[[tour.id, opponent.id]]

      TourEntry.new(
        tour: tour, state: tour_state(tour), deadline: tour.tournament_round&.deadline,
        lineup_set: !my_lineup.nil?, match: match, opponent: opponent,
        my_lineup: my_lineup, opponent_lineup: opponent_lineup,
        my_played: played_count(my_lineup), opponent_played: played_count(opponent_lineup)
      )
    end

    def sort_key(row)
      due = actionable_deadlines(row).min

      [tier(row), due ? 0 : 1, due || nearest_deadline(row) || SORTS_LAST, row.league.id]
    end

    def tier(row)
      return STATE_PRIORITY[:open] if running_auction?(row)

      row.tours.map { |entry| STATE_PRIORITY.fetch(entry.state, STATE_PRIORITY.size) }.min ||
        STATE_PRIORITY.size
    end

    def nearest_deadline(row)
      row.tours.filter_map(&:deadline).min
    end

    def actionable_deadlines(row)
      open_deadlines = row.tours.select { |entry| entry.state == :open }.map(&:deadline)

      (open_deadlines + [(row.auction_deadline if running_auction?(row))]).compact
    end

    def running_auction?(row)
      RUNNING_AUCTION_STATES.include?(row.auction_state)
    end

    # A rescheduled round is never re-locked — it stays `postponed` while its matches are played —
    # so it is told apart from `locked` by name only, and everything that follows from "the round
    # is under way" (the score line, the head colour, the rank) still applies to it.
    def tour_state(tour)
      return nil unless tour
      return :open if tour.set_lineup?
      return :in_play if tour.locked?
      return :postponed if tour.postponed?
      return :finished if tour.closed?

      :upcoming
    end

    def active_tour_ids
      @active_tour_ids ||= teams.flat_map { |team| team.league.active_tours.map(&:id) }.uniq
    end

    def played_count(lineup)
      lineup && played_counts.fetch(lineup.id, 0)
    end

    def played_counts
      @played_counts ||= load_played_counts
    end

    def load_played_counts
      lineup_ids = lineups_by_pair.values.map(&:id)
      return {} if lineup_ids.empty?

      ::MatchPlayer.main_with_score.reorder(nil).where(lineup_id: lineup_ids).group(:lineup_id).count
    end

    def matches_by_pair
      @matches_by_pair ||= load_matches_by_pair
    end

    def load_matches_by_pair
      return {} if active_tour_ids.empty?

      team_ids = teams.map(&:id)
      ::Match.where(tour_id: active_tour_ids)
             .where('host_id IN (:ids) OR guest_id IN (:ids)', ids: team_ids)
             .includes(:host, :guest)
             .each_with_object({}) do |match, acc|
               acc[[match.tour_id, match.host_id]] = match if team_ids.include?(match.host_id)
               acc[[match.tour_id, match.guest_id]] = match if team_ids.include?(match.guest_id)
             end
    end

    def lineups_by_pair
      @lineups_by_pair ||= load_lineups_by_pair
    end

    def load_lineups_by_pair
      return {} if active_tour_ids.empty?

      wanted = teams.map(&:id) + matches_by_pair.values.flat_map { |m| [m.host_id, m.guest_id] }
      ::Lineup.where(tour_id: active_tour_ids, team_id: wanted.uniq)
              .index_by { |lineup| [lineup.tour_id, lineup.team_id] }
    end

    def auction_fields(league)
      auction = running_auction(league)
      return upcoming_auction_fields(league) unless auction

      case auction.status
      when 'sales' then { auction: auction, auction_state: :sales, auction_deadline: auction.deadline }
      when 'blind_bids' then bids_fields(auction)
      else { auction: auction, auction_state: :live }
      end
    end

    def running_auction(league)
      league.auctions
            .sort_by { |auction| auction.number.to_i }
            .find { |auction| auction.sales? || auction.blind_bids? || auction.live? }
    end

    def bids_fields(auction)
      round = auction.auction_rounds.find(&:active?)

      { auction: auction, auction_state: :bids, auction_deadline: round&.deadline, auction_round: round }
    end

    def upcoming_auction_fields(league)
      auction = league.auctions.select(&:initial?).min_by { |candidate| candidate.number.to_i }
      return {} unless auction

      { auction: auction, auction_state: :upcoming,
        auction_deadline: auction.deadline, auction_month: auction.base_date.presence }
    end
  end
end
