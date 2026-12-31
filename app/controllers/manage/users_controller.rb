module Manage
  class UsersController < BaseController
    def index
      @users = User.includes(:user_profile).order(id: :desc)
      @users = @users.where(id: params[:id]) if params[:id].present?
      @users = @users.where('email ILIKE ?', "%#{params[:email]}%") if params[:email].present?
      @users = @users.page(params[:page]).per(PER_PAGE)
    end

    def show
      @user = User.includes(:user_profile, :user_titles, teams: %i[league tournament results]).find(params.expect(:id))
      @results = Result.joins(:team).where(teams: { user_id: @user.id }).includes(league: :season, team: :tournament).order(id: :desc)
    end

    def update
      user = User.find(params.expect(:id))
      profile = user.user_profile || user.create_user_profile!
      profile.update!(user_profile_params)

      redirect_to manage_user_path(user)
    end

    private

    def user_profile_params
      params.expect(user_profile: [:mcp_enabled])
    end
  end
end
