class TournamentRound < ApplicationRecord
  belongs_to :tournament
  belongs_to :season

  has_many :national_matches, dependent: :destroy
  has_many :round_players, dependent: :destroy
  has_many :tournament_matches, dependent: :destroy
  has_many :tours, -> { order(:id) }, dependent: :destroy, inverse_of: :tournament_round
  has_many :lineups, through: :tours

  delegate :fanta?, :mantra?, to: :tournament

  scope :by_tournament, ->(tournament_id) { where(tournament: tournament_id) }
  scope :by_season, ->(season_id) { where(season: season_id) }
  scope :moderated, -> { where.not(moderated_at: nil) }
  scope :live_scores_tournament, lambda {
    joins(:tournament).where(tournaments: { live_scores_enabled: true, source: Tournament.sources[:fotmob] })
  }
  # matches are played while the tour is locked OR postponed (a rescheduled tour stays `postponed`,
  # never re-locked), so both count for live scoring — mirrors the app-wide `locked_or_postponed?`
  LIVE_TOUR_STATUSES = [Tour.statuses[:locked], Tour.statuses[:postponed]].freeze
  SCHEDULE_TOUR_STATUSES = [Tour.statuses[:set_lineup], *LIVE_TOUR_STATUSES].freeze

  scope :live_scores_candidates, lambda {
    live_scores_tournament.joins(:tours).where(tours: { status: LIVE_TOUR_STATUSES }).distinct
  }
  scope :schedule_refresh_candidates, lambda {
    live_scores_tournament.joins(:tours)
                          .where(tours: { status: SCHEDULE_TOUR_STATUSES })
                          .where('tournament_rounds.schedule_refreshed_at IS NULL OR ' \
                                 'tournament_rounds.schedule_refreshed_at < ?', 1.day.ago)
                          .distinct
  }

  CALENDAR_REFRESH_INTERVAL = 2.weeks
  CALENDAR_REFRESH_BATCH = 1

  scope :calendar_refresh_candidates, lambda {
    live_scores_tournament.joins(:tours)
                          .where(tours: { status: Tour.statuses[:inactive] })
                          .where(season_id: Season.order(:id).last&.id)
                          .where('tournament_rounds.schedule_refreshed_at IS NULL OR ' \
                                 'tournament_rounds.schedule_refreshed_at < ?', CALENDAR_REFRESH_INTERVAL.ago)
                          .order(Arel.sql('tournament_rounds.schedule_refreshed_at ASC NULLS FIRST'))
                          .distinct
                          .limit(CALENDAR_REFRESH_BATCH)
  }

  MODERATED_HOURS = 18

  def matches
    tournament.national? ? national_matches : tournament_matches
  end

  def eurocup_players
    return [] unless tournament.eurocup?

    round_players.by_club(clubs_ids)
  end

  def clubs_ids
    tournament_matches.pluck(:host_club_id, :guest_club_id).flatten
  end

  def finished?
    return @finished unless @finished.nil?

    @finished = [tournament_matches, national_matches].any? { |matches| matches_finished?(matches) }
  end

  def time_to_deadline
    return '' unless deadline

    TimeDifference.between(deadline, Time.zone.now).in_general
  end

  def closing_time
    return unless moderated_at

    moderated_at + MODERATED_HOURS.hours
  end

  def best_lineups
    return @best_lineups if defined?(@best_lineups)

    max_score = lineups.maximum(:final_score)
    return @best_lineups = [] if max_score.to_f <= 0

    @best_lineups = lineups.where(final_score: max_score).to_a
  end

  def worst_lineups
    return @worst_lineups if defined?(@worst_lineups)

    min_score = lineups.where('final_score > 0').minimum(:final_score)
    return @worst_lineups = [] unless min_score

    @worst_lineups = lineups.where(final_score: min_score).to_a
  end

  def best_bench
    @best_bench ||= lineups.includes(match_players: :round_player).max_by(&:average_bench)
  end

  def ordered_national_matches
    matches_by_kickoff(national_matches.includes(:host_team, :guest_team))
  end

  def ordered_tournament_matches
    matches_by_kickoff(tournament_matches.includes(:host_club, :guest_club))
  end

  private

  def matches_by_kickoff(matches)
    matches.sort_by { |match| [match.utc_datetime ? 0 : 1, match.utc_datetime&.to_i || match.id] }
  end

  def matches_finished?(matches)
    matches.exists? && !matches.where.not(status: :finished).exists?
  end
end
