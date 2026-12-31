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
  end

  describe 'PATCH #update' do
    let(:user) { create(:user, :with_profile) }

    def switch(value)
      patch manage_user_path(user), params: { user_profile: { mcp_enabled: value } }
    end

    def offered_value
      response.parsed_body.at_css('.mcp-access input[name="user_profile[mcp_enabled]"]')['value']
    end

    context 'when user is logged out' do
      before { switch(true) }

      it { expect(response).to redirect_to('/users/sign_in') }
      it { expect(user.reload).not_to be_mcp_enabled }
    end

    context 'when moderator is logged in' do
      before do
        sign_in create(:moderator)
        switch(true)
      end

      it { expect(response).to redirect_to(leagues_path) }
      it { expect(user.reload).not_to be_mcp_enabled }
    end

    context 'when admin is logged in' do
      login_admin

      it 'opens access', :aggregate_failures do
        switch(true)

        expect(user.reload).to be_mcp_enabled
        expect(response).to redirect_to(manage_user_path(user))
      end

      it 'closes access' do
        user.user_profile.update!(mcp_enabled: true)
        switch(false)

        expect(user.reload).not_to be_mcp_enabled
      end

      it 'opens access for a manager without a profile' do
        user.user_profile.destroy!
        switch(true)

        expect(user.reload).to be_mcp_enabled
      end

      it 'changes nothing else in the profile' do
        patch manage_user_path(user), params: { user_profile: { mcp_enabled: true, tg_chat_id: 666 } }

        expect(user.user_profile.reload.tg_chat_id).to be_nil
      end

      it 'offers to open closed access' do
        get manage_user_path(user)

        expect(offered_value).to eq('true')
      end

      it 'offers to close open access' do
        user.user_profile.update!(mcp_enabled: true)
        get manage_user_path(user)

        expect(offered_value).to eq('false')
      end
    end
  end
end
