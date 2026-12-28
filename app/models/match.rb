class Match < ApplicationRecord
  belongs_to :tour
  belongs_to :host, class_name: 'Team'
  belongs_to :guest, class_name: 'Team'

  delegate :tournament_round, to: :tour

  scope :by_team, ->(team_id) { where('host_id = ? OR guest_id = ?', team_id, team_id) }
  scope :by_team_and_tour, ->(team_id, tour_id) { where(tour_id: tour_id).where('host_id = ? OR guest_id = ?', team_id, team_id) }
  scope :by_league, ->(league_id) { includes(:tour).where(tours: { league_id: league_id }) }

  def host_lineup
    return @host_lineup if defined?(@host_lineup)

    @host_lineup = Lineup.find_by(tour: tour, team: host)
  end

  def guest_lineup
    return @guest_lineup if defined?(@guest_lineup)

    @guest_lineup = Lineup.find_by(tour: tour, team: guest)
  end

  def host_score
    host_lineup&.total_score.to_f
  end

  def autobot(preview: true)
    [guest_lineup, host_lineup].compact.map { |lineup| Substitutes::AutoBot.call(lineup, preview: preview) }
  end

  def guest_score
    guest_lineup&.total_score.to_f
  end

  def host_goals
    @host_goals ||= host_lineup ? host_lineup.goals : 0
  end

  def guest_goals
    @guest_goals ||= guest_lineup ? guest_lineup.goals : 0
  end

  def scored_goals(team)
    host == team ? host_goals : guest_goals
  end

  def missed_goals(team)
    host == team ? guest_goals : host_goals
  end

  def host_win?
    host_goals > guest_goals
  end

  def guest_win?
    guest_goals > host_goals
  end

  def draw?
    host_goals == guest_goals
  end
end
