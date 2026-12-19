module Api
  class TournamentsController < ApplicationController
    skip_before_action :authenticate_user!, only: %i[index]

    respond_to :json

    def index
      show_clubs = params[:clubs] == 'true'
      render json: { data: Tournament.active.map { |t| TournamentSerializer.new(t, clubs: show_clubs) } }
    end
  end
end
