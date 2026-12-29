module Api
  class LeaguesController < Api::ApplicationController
    skip_before_action :authenticate_user!, only: %i[index show]

    respond_to :json

    helper_method :league

    def index
      leagues = filtered_leagues.to_a
      with_results = league_ids_with_results(leagues)
      data = leagues.map { |l| LeagueBaseSerializer.new(l, leagues_with_results: with_results) }

      render json: { data: data }
    end

    def show
      if league
        render json: { data: LeagueSerializer.new(league) }
      else
        not_found
      end
    end

    private

    def league
      return @league if defined?(@league)

      @league = League.includes(:division, :season, :tournament, :tours, results: :team).find_by(id: params[:id])
    end

    def filtered_leagues
      League.serial_order.includes(:division, :season, :tournament, :tours).viewable
            .by_season(filter[:season_id])
            .by_tournament(filter[:tournament_id])
            .without_demo_from_old_seasons
    end

    def league_ids_with_results(leagues)
      Result.where(league_id: leagues.map(&:id)).distinct.pluck(:league_id).to_set
    end

    def filter
      params.fetch(:filter, {}).permit(:season_id, :tournament_id)
    end
  end
end
