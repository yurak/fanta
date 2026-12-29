module Api
  class MatchesController < ApplicationController
    skip_before_action :authenticate_user!, only: %i[show]

    respond_to :json

    def show
      return not_found unless match

      render json: { data: MatchSerializer.new(Matches::Detail.call(match)) }
    end

    private

    def match
      return @match if defined?(@match)

      @match = Match.includes(:host, :guest, tour: [:league, { tournament_round: :tournament }])
                    .find_by(id: params[:id])
    end
  end
end
