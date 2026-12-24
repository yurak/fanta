module Api
  class TeamOrderController < Api::ApplicationController
    def show
      render json: payload
    end

    def update
      mine = current_user.teams.index_by(&:id)

      Team.transaction do
        Array(params[:team_ids]).map(&:to_i).each_with_index do |id, index|
          mine[id]&.update_column(:nav_position, index) # rubocop:disable Rails/SkipsModelValidations
        end
      end

      current_user.teams.reload
      render json: payload
    end

    private

    def payload
      { data: rows.map { |team| TeamOrderRowSerializer.new(team) },
        meta: { back_path: user_path(current_user) } }
    end

    def rows
      current_user.ordered_teams
    end
  end
end
