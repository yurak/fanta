class Team < ApplicationRecord
  belongs_to :league, optional: true
  belongs_to :user, optional: true
  belongs_to :tournament, optional: true

  has_many :joins, dependent: :destroy
  has_many :auction_bids, dependent: :destroy
  has_many :player_teams, dependent: :destroy
  has_many :players, through: :player_teams

  has_many :lineups, -> { order(tour_id: :desc) }, dependent: :destroy, inverse_of: :team

  has_many :host_matches, foreign_key: 'host_id', class_name: 'Match', dependent: :destroy, inverse_of: :host
  has_many :guest_matches, foreign_key: 'guest_id', class_name: 'Match', dependent: :destroy, inverse_of: :guest

  has_many :results, dependent: :destroy
  has_many :transfers, dependent: :destroy
  has_many :notifications, dependent: :destroy
  has_many :assistant_questions, dependent: :destroy

  MAX_PLAYERS = 26
  MIN_GK = 3
  MIN_GK_INIT = 1
  DEFAULT_BUDGET = 260
  RESERVED_BUDGET = 40
  INITIAL_BUDGET = 220
  SLOTS_BY_AUCTION = 5
  JOIN_SLOTS = 11
  TRANSFER_SLOTS = 16
  RESERVE_TRANSFER_SLOTS = [0, 2, 4, 6, 8, 10, 12, 14, 16, 18, 20].freeze

  validates :name, presence: true, length: { in: 2..24 }
  validates :code, presence: true, length: { in: 2..3 }, format: { with: /\A[0-9a-zA-Z]+\z/ }
  validates :human_name, length: { in: 2..24 }

  scope :by_tournament, ->(tournament_id) { where(tournament_id: tournament_id) }

  def self.generate_name(human_name, user_id, tournament = nil)
    base = "#{human_name.to_s.delete(" \t\r\n")[0..6]}_#{user_id}".downcase
    suffix = tournament&.slug_suffix.presence
    return "#{base}_#{Team.last&.id.to_i + 1}" if suffix.nil?

    free_name("#{base}_#{suffix}", user_id)
  end

  def self.free_name(candidate, user_id)
    taken = where(user_id: user_id).where('name LIKE ?', "#{candidate}%").pluck(:name).to_set
    return candidate unless taken.include?(candidate)

    counter = 2
    counter += 1 while taken.include?("#{candidate}#{counter}")
    "#{candidate}#{counter}"
  end
  private_class_method :free_name

  def reset
    players.clear
    update(budget: DEFAULT_BUDGET, transfer_slots: TRANSFER_SLOTS)
  end

  def tournament
    super || league&.tournament
  end

  def league_matches
    @league_matches ||= matches.by_league(league&.id)
  end

  def transfers_by_auction(league_id = league&.id)
    transfers.by_league(league_id).newest_first
             .includes(:auction, player: [:positions, { club: :tournament }])
             .group_by(&:auction)
  end

  def transfer_leagues
    @transfer_leagues ||= League.includes(:season)
                                .where(id: transfers.select(:league_id))
                                .sort_by { |l| -(l.season&.start_year || 0) }
  end

  def tm_price
    players.sum(&:tm_price)
  end

  def logo_path
    logo_url.presence || ActionController::Base.helpers.asset_path('default_logo.png')
  end

  def next_round
    return unless league

    @next_round ||= league.active_tour || league.tours.inactive.first
  end

  def assistant_tour
    return unless league

    current = league.active_tour
    return current if current&.set_lineup?

    league.tours.inactive.reorder(:number).first
  end

  def assistant_available_for?(user)
    return false unless user.admin? && user_id == user.id
    return false if league.nil? || league.fanta? || league.tournament.national?

    assistant_tour.present?
  end

  def absences_checked_at(tour)
    club_ids = players.pluck(:club_id).uniq
    matches = tour.tournament_round.tournament_matches.scheduled.where.not(page_url: '')
    checks = matches.where(host_club_id: club_ids).or(matches.where(guest_club_id: club_ids)).pluck(:absences_checked_at)

    checks.min if checks.all?
  end

  def opponent_by_match(match)
    match.host == self ? match.guest : match.host
  end

  def next_match
    return unless next_round

    @next_match ||= Match.by_team_and_tour(id, next_round.id).first
  end

  def next_opponent
    return unless next_match

    next_match.host == self ? next_match.guest : next_match.host
  end

  def players_not_in(lineup)
    return unless lineup

    lineup_players_ids = lineup.match_players.map { |mp| mp.round_player.player_id }
    not_played_ids = players.where.not(id: lineup_players_ids).ids
    RoundPlayer.by_tournament_round(lineup.tournament_round.id)
               .where(player_id: not_played_ids)
               .includes(:club, :tournament_round, player: [:national_team, :positions, { club: :tournament }])
  end

  def best_lineup
    return unless league

    lineups.by_league(league.id).max_by(&:total_score)
  end

  def vacancies
    MAX_PLAYERS - players.count
  end

  def vacancies?
    !full_squad?
  end

  def full_squad?
    vacancies.zero?
  end

  def max_rate
    return 0 if vacancies <= 0

    budget - vacancies + 1
  end

  def max_rate_by(auction_bid)
    return 0 if vacancies <= 0

    round_budget(auction_bid.auction_round) - auction_bid.player_bids.count + 1
  end

  def round_budget(auction_round)
    budget + auction_round.budget_limit - DEFAULT_BUDGET
  end

  def reserved_budget(auction_round)
    DEFAULT_BUDGET - auction_round.budget_limit
  end

  def sales_period?
    return false unless league

    league.auctions.sales.any?
  end

  def available_transfers
    return 0 if transfer_slots.zero?
    return 0 unless sales_auction

    transfer_slots - RESERVE_TRANSFER_SLOTS[league.auction_number - sales_auction.number]
  end

  def prepared_sales_count
    return 0 unless current_auction

    player_teams.transferable.count + transfers.outgoing.by_auction(current_auction.id).count
  end

  def spent_budget(auction)
    return 0 unless auction

    transfers.incoming.by_auction(auction).sum(&:price)
  end

  def dumped_player_ids(auction)
    transfers.outgoing.by_auction(auction).pluck(:player_id)
  end

  def avg_ts
    return 0 if league_lineups_number.zero?
    return 0 unless league_result

    (results.by_league(league.id).last.total_score / league_lineups_number).round(2)
  end

  def avg_points
    return 0 if league_lineups_number.zero?
    return 0 unless league_result

    (results.by_league(league.id).last.points.to_f / league_lineups_number).round(2)
  end

  def league_lineups_number
    @league_lineups_number ||= league_lineups.size
  end

  def league_lineups
    return Lineup.none unless league

    @league_lineups ||= lineups.finished.by_league(league.id).includes(:team_module)
  end

  def league_result(league_id: league&.id)
    return unless league_id

    @league_result ||= results.by_league(league_id).last
  end

  private

  def matches
    @matches ||= Match.where('host_id = ? OR guest_id = ?', id, id).order(tour_id: :asc)
  end

  def current_auction
    @current_auction ||= league.auctions.initial_sales.first
  end

  def sales_auction
    @sales_auction ||= league.auctions.sales.first
  end
end
