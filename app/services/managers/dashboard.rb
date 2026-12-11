module Managers
  class Dashboard < ApplicationService
    Row = Struct.new(
      :league, :team,
      :tour, :tour_state, :tour_deadline, :lineup_set,
      :auction, :auction_state, :auction_deadline, :auction_month, :auction_round,
      keyword_init: true
    )

    IN_PLAY_STATUSES = %w[locked postponed].freeze
    STATE_PRIORITY = { open: 0, upcoming: 1, in_play: 2, finished: 3 }.freeze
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
        **auction_fields(league)
      )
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

    def tour_state(tour)
      return nil unless tour
      return :open if tour.set_lineup?
      return :in_play if IN_PLAY_STATUSES.include?(tour.status)
      return :finished if tour.closed?

      :upcoming
    end

    def lineup_pairs
      @lineup_pairs ||= begin
        tour_ids = teams.filter_map { |team| team.league.active_tour&.id }

        if tour_ids.empty?
          Set.new
        else
          ::Lineup.where(tour_id: tour_ids, team_id: teams.map(&:id)).pluck(:tour_id, :team_id).to_set
        end
      end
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
