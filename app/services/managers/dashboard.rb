module Managers
  class Dashboard < ApplicationService
    Row = Struct.new(
      :league, :team,
      :tour, :tour_state, :tour_deadline, :lineup_set,
      :match, :opponent, :my_lineup, :opponent_lineup,
      :auction, :auction_state, :auction_deadline, :auction_month, :auction_round,
      keyword_init: true
    )

    # `postponed` shares a tier with `in_play` deliberately: it is the same situation for the
    # manager — his lineup is locked in and scores are arriving — and only the wording differs,
    # because a rescheduled round has matches still ahead of it. Equal tiers leave the order of
    # these two decided by deadline, exactly as it was when they were one state.
    STATE_PRIORITY = { open: 0, in_play: 1, postponed: 1, upcoming: 2, finished: 3 }.freeze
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
      tour = league.active_tour

      Row.new(
        league: league, team: team,
        tour: tour, tour_state: tour_state(tour), tour_deadline: tour&.tournament_round&.deadline,
        lineup_set: tour ? lineup_pairs.include?([tour.id, team.id]) : false,
        **fixture_fields(tour, team),
        **auction_fields(league)
      )
    end

    def fixture_fields(tour, team)
      match = tour && matches_by_pair[[tour.id, team.id]]
      opponent = match && (match.host_id == team.id ? match.guest : match.host)

      {
        match: match, opponent: opponent,
        my_lineup: tour && lineups_by_pair[[tour.id, team.id]],
        opponent_lineup: opponent && lineups_by_pair[[tour.id, opponent.id]]
      }
    end

    def sort_key(row)
      due = actionable_deadlines(row).min

      [tier(row), due ? 0 : 1, due || row.tour_deadline || Time.zone.at(0), row.league.id]
    end

    def tier(row)
      return STATE_PRIORITY[:open] if running_auction?(row)

      STATE_PRIORITY.fetch(row.tour_state, STATE_PRIORITY.size)
    end

    def actionable_deadlines(row)
      [(row.tour_deadline if row.tour_state == :open),
       (row.auction_deadline if running_auction?(row))].compact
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

    def lineup_pairs
      @lineup_pairs ||= lineups_by_pair.keys.to_set
    end

    def active_tour_ids
      @active_tour_ids ||= teams.filter_map { |team| team.league.active_tour&.id }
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
