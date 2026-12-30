class League < ApplicationRecord
  COLORS = %w[#007bff #fd7e14 #28a745 #6c757d #ffc107 #dc3545 #6f42c1 #20c997 #e83e8c #17a2b8 #6610f2].freeze
  FANTA = 'fanta'.freeze
  MANTRA = 'mantra'.freeze

  belongs_to :division, optional: true
  belongs_to :season
  belongs_to :tournament

  has_many :auctions, -> { order(:id) }, dependent: :destroy, inverse_of: :league
  has_many :teams, -> { order(:id) }, dependent: :destroy, inverse_of: :league
  has_many :players, through: :teams
  has_many :transfers, dependent: :destroy
  has_many :tours, -> { order(:number) }, dependent: :destroy, inverse_of: :league
  has_many :results, dependent: :destroy
  has_many :ordered_results, -> { ordered }, class_name: 'Result', dependent: nil, inverse_of: :league

  delegate :fanta?, :mantra?, to: :tournament

  enum :auction_type, { blind_bids: 0, live: 1 }
  enum :cloning_status, { unclonable: 0, cloneable: 1 }
  enum :status, { initial: 0, active: 1, archived: 2 }
  enum :transfer_status, { closed: 0, open: 1 }

  validates :name, presence: true, uniqueness: { scope: :season_id }
  validates :join_code, uniqueness: true, allow_blank: true,
                        format: { with: /\A[A-Z0-9]+\z/ }
  validate :only_one_default_per_tournament, if: -> { default_for_join? }

  before_validation :normalize_join_code
  before_validation :reset_auction_number_for_fanta, if: -> { tournament&.fanta? }
  before_save :generate_join_code, if: -> { open_for_join? && join_code.blank? }

  scope :by_tournament, ->(tournament_id) { where(tournament_id: tournament_id) if tournament_id.present? }
  scope :open_for_join, -> { where(open_for_join: true) }
  scope :by_season, ->(season_id) { where(season_id: season_id) if season_id.present? }
  scope :with_division, -> { where.not(division: { id: nil }) }
  scope :viewable, -> { active.or(archived) }
  scope :without_demo_from_old_seasons, -> { where('leagues.demo = ? OR leagues.season_id = ?', false, Season.last.id) }
  scope :serial_order, lambda {
    left_joins(:division)
      .order(
        Arel.sql(<<~SQL.squish)
          season_id DESC,
          tournament_id ASC,
          CASE WHEN division_id IS NULL THEN 1 ELSE 0 END,
          divisions.level ASC,
          divisions.number ASC,
          leagues.id ASC
        SQL
      )
  }

  def all_tours_closed?
    tours.any? && tours.all?(&:closed?)
  end

  def division_with_name
    return name unless division

    "#{name} (#{division.name})"
  end

  ACTIVE_TOUR_PRIORITY = { 'set_lineup' => 0, 'locked' => 1, 'inactive' => 2, 'closed' => 3 }.freeze
  RUNNING_TOUR_STATUSES = %w[set_lineup locked].freeze

  def active_tour
    return @active_tour if defined?(@active_tour)

    @active_tour = tours.loaded? ? earliest_loaded_tour : earliest_queried_tour
  end

  def active_tours(limit: 2)
    running_tours.first(limit).presence || [active_tour].compact
  end

  def leader
    result = results.find { |r| r.live_position == 1 }
    result&.team
  end

  def type
    fanta? ? FANTA : MANTRA
  end

  def chart_data
    return {} if tours.closed.blank?

    positions = results.each_with_object([]).with_index do |(result, array), index|
      history_arr = JSON.parse(result.history).drop(1)
      team_pos_arr = history_arr.each_with_object([]) { |round, pos_arr| pos_arr << round&.fetch('pos') }
      array << { label: result.team.human_name, data: team_pos_arr, borderColor: COLORS[index], backgroundColor: COLORS[index] }
    end

    { labels: (1..tours.closed.last.number).to_a, datasets: positions }.to_json
  end

  private

  def running_tours
    @running_tours ||= candidate_running_tours.sort_by { |tour| running_tour_sort_key(tour) }
  end

  def candidate_running_tours
    return tours.select { |tour| RUNNING_TOUR_STATUSES.include?(tour.status) } if tours.loaded?

    tours.where(status: RUNNING_TOUR_STATUSES).eager_load(:tournament_round).to_a
  end

  def running_tour_sort_key(tour)
    [tour.set_lineup? ? 0 : 1, loaded_deadline_key(tour), tour.number.to_i, tour.id]
  end

  def earliest_loaded_tour
    tours.min_by { |tour| tour_sort_key(tour) }
  end

  def tour_sort_key(tour)
    rank = ACTIVE_TOUR_PRIORITY.fetch(tour.status, 4)
    direction = tour.closed? ? -1 : 1

    [rank, direction * loaded_deadline_key(tour), direction * tour.number.to_i, direction * tour.id]
  end

  def loaded_deadline_key(tour)
    return Float::INFINITY unless tour.association(:tournament_round).loaded?

    tour.tournament_round&.deadline&.to_i || Float::INFINITY
  end

  def earliest_queried_tour
    closed = Tour.statuses[:closed]

    tours.eager_load(:tournament_round)
         .reorder(Arel.sql(<<~SQL.squish))
           CASE
             WHEN tours.status = #{Tour.statuses[:set_lineup]} THEN 0
             WHEN tours.status = #{Tour.statuses[:locked]} THEN 1
             WHEN tours.status = #{Tour.statuses[:inactive]} THEN 2
             WHEN tours.status = #{closed} THEN 3
             ELSE 4
           END,
           CASE WHEN tours.status = #{closed} THEN -EXTRACT(EPOCH FROM tournament_rounds.deadline)
                ELSE EXTRACT(EPOCH FROM tournament_rounds.deadline) END,
           CASE WHEN tours.status = #{closed} THEN -tours.number ELSE tours.number END,
           CASE WHEN tours.status = #{closed} THEN -tours.id ELSE tours.id END
         SQL
         .first
  end

  def generate_join_code
    loop do
      self.join_code = Array.new(6) { ('A'..'Z').to_a.sample }.join
      break unless League.exists?(join_code: join_code)
    end
  end

  def reset_auction_number_for_fanta
    self.auction_number = 0
  end

  def only_one_default_per_tournament
    exists = League.where(tournament_id: tournament_id, open_for_join: true, default_for_join: true)
                   .where.not(id: id)
                   .exists?
    errors.add(:default_for_join, :taken) if exists
  end

  def normalize_join_code
    self.join_code = join_code.presence&.upcase
  end
end
