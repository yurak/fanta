RSpec.describe 'Manage::Users' do
  describe 'GET #index' do
    context 'when user is logged out' do
      before { get manage_users_path }

      it { expect(response).to redirect_to('/users/sign_in') }
    end

    context 'when regular user is logged in' do
      login_user

      before { get manage_users_path }

      it { expect(response).to redirect_to(leagues_path) }
    end

    context 'when admin is logged in' do
      login_admin

      let!(:user_one) { create(:user, email: 'alice@example.com', name: 'Alice') }

      before do
        create(:user, email: 'bob@example.com', name: 'Bob')
        get manage_users_path
      end

      it { expect(response).to be_successful }
      it { expect(response).to render_template(:index) }

      it 'shows alice when no filter' do
        expect(response.body).to include('alice@example.com')
      end

      it 'shows bob when no filter' do
        expect(response.body).to include('bob@example.com')
      end

      it 'shows newest users first' do
        alice_pos = response.body.index('alice@example.com')
        bob_pos = response.body.index('bob@example.com')
        expect(bob_pos).to be < alice_pos
      end

      it 'filters by id — shows match' do
        get manage_users_path, params: { id: user_one.id }
        expect(response.body).to include('alice@example.com')
      end

      it 'filters by id — hides non-match' do
        get manage_users_path, params: { id: user_one.id }
        expect(response.body).not_to include('bob@example.com')
      end

      it 'filters by email — shows match' do
        get manage_users_path, params: { email: 'alice' }
        expect(response.body).to include('alice@example.com')
      end

      it 'filters by email — hides non-match' do
        get manage_users_path, params: { email: 'alice' }
        expect(response.body).not_to include('bob@example.com')
      end

      it 'filters by email ignoring case' do
        get manage_users_path, params: { email: 'ALICE' }
        expect(response.body).to include('alice@example.com')
      end

      it 'filters by email ignoring case — hides non-match' do
        get manage_users_path, params: { email: 'ALICE' }
        expect(response.body).not_to include('bob@example.com')
      end

      it 'filters by a partial email fragment' do
        get manage_users_path, params: { email: 'Example.COM' }
        expect(response.body).to include('alice@example.com')
      end

      it 'shows reset link when filter is applied' do
        get manage_users_path, params: { email: 'alice' }
        expect(response.body).to include(manage_users_path)
      end
    end
  end

  describe 'GET #show' do
    let(:user) { create(:user, name: 'Charlie', email: 'charlie@example.com') }

    context 'when user is logged out' do
      before { get manage_user_path(user) }

      it { expect(response).to redirect_to('/users/sign_in') }
    end

    context 'when regular user is logged in' do
      login_user

      before { get manage_user_path(user) }

      it { expect(response).to redirect_to(leagues_path) }
    end

    context 'when admin is logged in' do
      login_admin

      before { get manage_user_path(user) }

      it { expect(response).to be_successful }
      it { expect(response).to render_template(:show) }

      it 'displays user email' do
        expect(response.body).to include('charlie@example.com')
      end

      it 'displays user name' do
        expect(response.body).to include('Charlie')
      end
    end

    context 'when user has teams' do
      login_admin

      before do
        create(:team, user: user, human_name: 'Charlies FC')
        get manage_user_path(user)
      end

      it 'shows the team' do
        expect(response.body).to include('Charlies FC')
      end
    end

    context 'when user has titles' do
      login_admin

      before do
        create(:user_title, user: user, championship_number: 1, season: '2023/24')
        get manage_user_path(user)
      end

      it 'shows the championships section' do
        expect(response.body).to include(I18n.t('manage.users.section_titles'))
      end

      it 'shows the championship number' do
        expect(response.body).to include('#1')
      end

      it 'shows the season' do
        expect(response.body).to include('2023/24')
      end
    end

    context 'when user has no titles' do
      login_admin

      before { get manage_user_path(user) }

      it 'shows no titles message' do
        expect(response.body).to include(I18n.t('manage.users.no_titles'))
      end
    end

    context 'when the user has signed in from the app' do
      login_admin

      before do
        ApiToken.issue!(user, name: 'Pixel 8', platform: 'android', os_version: '14',
                              app_version: '1.4.2')
        get manage_user_path(user)
      end

      it 'shows the devices section' do
        expect(response.body).to include(I18n.t('manage.users.section_devices'))
      end

      it 'names the device' do
        expect(response.body).to include('Pixel 8')
      end

      it 'shows the platform' do
        expect(response.body).to include('android')
      end

      it 'shows the app build, which is what a bug report has to be placed against' do
        expect(response.body).to include('1.4.2')
      end

      it 'says the token has not been used yet' do
        expect(response.body).to include(I18n.t('manage.users.device_never_used'))
      end

      # The digest is the stored half of a credential. Nothing on this page needs it.
      it 'never prints the digest' do
        expect(response.body).not_to include(ApiToken.last.digest)
      end
    end

    context 'when a device token has lapsed' do
      login_admin

      before do
        ApiToken.issue!(user, name: 'Old phone')
        ApiToken.last.update_column(:expires_at, 1.day.ago) # rubocop:disable Rails/SkipsModelValidations
        get manage_user_path(user)
      end

      it 'still lists the device' do
        expect(response.body).to include('Old phone')
      end

      it 'marks it as expired rather than showing a date that has passed' do
        expect(response.body).to include(I18n.t('manage.users.device_expired'))
      end
    end

    context 'when the user has never signed in from the app' do
      login_admin

      before { get manage_user_path(user) }

      it 'says so' do
        expect(response.body).to include(I18n.t('manage.users.no_devices'))
      end
    end

    context 'with several devices' do
      login_admin

      before do
        ApiToken.issue!(user, name: 'Stale tablet')
        ApiToken.last.update_column(:last_used_at, 10.days.ago) # rubocop:disable Rails/SkipsModelValidations
        ApiToken.issue!(user, name: 'Daily phone')
        ApiToken.last.update_column(:last_used_at, 1.hour.ago) # rubocop:disable Rails/SkipsModelValidations
        get manage_user_path(user)
      end

      # Postgres hands back an unordered relation in heap order, and every API request rewrites
      # the row it touches, so without an explicit order the list reshuffles as the app is used.
      it 'puts the most recently used device first' do
        expect(response.body.index('Daily phone')).to be < response.body.index('Stale tablet')
      end
    end
  end
end
