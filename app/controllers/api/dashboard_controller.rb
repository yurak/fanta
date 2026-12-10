module Api
  class DashboardController < Api::ApplicationController
    def show
      rows = ::Managers::Dashboard.call(current_user)

      render json: { data: rows.map { |row| DashboardRowSerializer.new(row) } }
    end
  end
end
