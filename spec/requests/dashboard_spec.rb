RSpec.describe 'Dashboard' do
  describe 'GET #index' do
    # The board is the manager's own standing in his own leagues, so there is nothing to show a
    # guest — unlike the leaderboard page, this one stays behind the login.
    context 'when user is logged out' do
      before { get dashboard_path }

      it { expect(response).to redirect_to('/users/sign_in') }
    end

    context 'when user is logged in' do
      login_user

      before { get dashboard_path }

      it { expect(response).to be_successful }
      it { expect(response).to render_template(:index) }
    end
  end
end
