module Api
  class ToursController < ApplicationController
    skip_before_action :authenticate_user!, only: %i[index show stats]

    respond_to :json

    def index
      return not_found unless league

      render json: { data: league_tours.map { |tour| TourBaseSerializer.new(tour) } }
    end

    def show
      return not_found unless tour

      render json: { data: TourSerializer.new(tour) }
    end

    def stats
      return not_found unless tour

      render json: {
        data: TourStatsSerializer.new(Tours::Stats.call(tour), national: tour.national?)
      }
    end

    private

    def league
      return @league if defined?(@league)

      @league = League.find_by(id: params[:league_id])
    end

    def league_tours
      @league_tours ||= league.tours.includes(:tournament_round).order(:number)
    end

    def tour
      return @tour if defined?(@tour)

      @tour = Tour.includes(:tournament_round, :league).find_by(id: params[:id])
    end
  end
end
