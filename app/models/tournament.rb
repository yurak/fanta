class Tournament < ApplicationRecord
  has_many :article_tags, dependent: :destroy
  has_many :clubs, dependent: :destroy
  has_many :leagues, dependent: :destroy
  has_many :links, -> { order(:id) }, dependent: :destroy, inverse_of: :tournament
  has_many :national_teams, dependent: :destroy
  has_many :player_season_stats, dependent: :destroy
  has_many :tournament_rounds, dependent: :destroy
  has_many :standings, dependent: :destroy
  has_many :joins, dependent: :destroy
  has_many :ec_clubs, foreign_key: 'ec_tournament_id', class_name: 'Club',
                      dependent: :destroy, inverse_of: :ec_tournament

  EUROPE_CL = 'europe'.freeze
  EURO = 'euro'.freeze
  ITALY = 'italy'.freeze

  enum :source, { fotmob: 0, sofascore: 1 }
  enum :mode, { mantra: 0, fanta: 1 }

  normalizes :short_name, with: ->(short_name) { short_name.strip.presence }

  validates :name, presence: true
  validates :code, presence: true, uniqueness: true
  validates :subscription_price, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true

  scope :with_clubs, -> { joins(:clubs).where.not(clubs: { status: :archived }).distinct }
  scope :with_ec_clubs, -> { joins(:ec_clubs).where.not(clubs: { status: :archived }).distinct }
  scope :with_national_teams, -> { where.not(national_teams: { id: nil }).where.not(national_teams: { status: 'archived' }) }
  scope :with_national, -> { joins(:national_teams).with_national_teams.distinct }
  scope :domestic, -> { where(eurocup: false).where.missing(:national_teams) }
  scope :active, -> { with_clubs.order(:id) + with_ec_clubs + with_national }
  scope :open_join, -> { where(open_join: true) }
  scope :with_join_stats, lambda {
    submitted_statuses = [AuctionBid.statuses[:submitted], AuctionBid.statuses[:completed], AuctionBid.statuses[:processed]]
    select(
      'tournaments.*',
      "COUNT(DISTINCT CASE WHEN leagues.status = #{League.statuses[:active]} THEN teams.id END) AS active_teams_count",
      "COUNT(DISTINCT CASE WHEN joins.status = #{Join.statuses[:pending]} " \
      "AND auction_bids.status IN (#{submitted_statuses.join(', ')}) THEN joins.id END) AS joins_count"
    )
      .joins('LEFT JOIN leagues ON leagues.tournament_id = tournaments.id')
      .joins('LEFT JOIN teams ON teams.league_id = leagues.id')
      .joins(
        'LEFT JOIN joins ON joins.tournament_id = tournaments.id ' \
        "AND joins.season_id = #{Season.last&.id.to_i}"
      )
      .joins('LEFT JOIN auction_bids ON auction_bids.id = joins.auction_bid_id')
      .group('tournaments.id')
  }

  def logo_path
    if File.exist?("app/assets/images/tournaments/#{code}.png")
      "tournaments/#{code}.png"
    else
      'tournaments/uefa.png'
    end
  end

  def national?
    national_teams.any?
  end
end
