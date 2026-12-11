module Api
  class DashboardController < Api::ApplicationController
    def show
      rows = ::Managers::Dashboard.call(current_user)

      render json: { data: rows.map { |row| DashboardRowSerializer.new(row) },
                     meta: { time_zone: current_user.iana_time_zone } }
    end
  end
end
