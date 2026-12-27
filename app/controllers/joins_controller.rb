class JoinsController < ApplicationController
  def index
    @has_active_leagues = current_user.active_leagues?
    @user_joins = user_joins
    @payments_history = JoinCharges::History.call(current_user)
    @tournaments = Tournament.open_join.where.not(id: joined_tournament_ids).with_join_stats
    mantra_tournament_ids = @tournaments.select(&:mantra?).map(&:id)
    @existing_teams = current_user.teams.where(tournament_id: mantra_tournament_ids).index_by(&:tournament_id)
  end

  def show
    @join = current_user.joins.find_by(id: params[:id])
    return redirect_to joins_path unless @join

    check_payment if params[:returned]
    @charge = @join.charge
  end

  private

  # An approved application leaves the list, unless it still has to be paid for.
  def user_joins
    joins = current_user.joins.where(season: Season.last)

    joins.where.not(status: %i[approved rejected])
         .or(joins.approved.where(id: JoinCharge.unpaid.select(:join_id)))
         .includes(:tournament, :auction_bid, :team, charge: :payments).order(created_at: :desc)
  end

  # The manager may be back from the bank before its webhook reaches us.
  def check_payment
    payment = @join.charge&.last_payment
    JoinPayments::Refresher.call(payment) if payment&.unsettled?
    @join.reload
  rescue Monobank::Error => e
    Rails.logger.warn("[monobank] return join=#{@join.id}: #{e.message}")
  end

  def joined_tournament_ids
    join_ids = current_user.joins.where.not(status: :rejected).where(season: Season.last).pluck(:tournament_id)

    mantra_team_ids = current_user.teams
                                  .joins(league: :tournament)
                                  .where(leagues: { status: :active }, tournaments: { mode: :mantra })
                                  .pluck('leagues.tournament_id')

    fanta_team_ids = current_user.teams
                                 .joins(league: :tournament)
                                 .where(leagues: { status: :active, open_for_join: true }, tournaments: { mode: :fanta })
                                 .pluck('leagues.tournament_id')

    (join_ids + mantra_team_ids + fanta_team_ids).uniq
  end
end
