RSpec.describe 'Users' do
  let(:other_user) { create(:user) }

  describe 'GET #show' do
    before do
      get user_path(other_user)
    end

    context 'when user is logged out' do
      it { expect(response).to redirect_to('/users/sign_in') }
      it { expect(response).to have_http_status(:found) }
    end

    context 'when user is logged in and show self data' do
      before do
        logged_user = create(:user)
        team = create(:team, user: logged_user)
        create(:tour, league: team.league)
        sign_in logged_user
        get user_path(logged_user)
      end

      it { expect(response).to be_successful }
      it { expect(response).to render_template(:show) }
      it { expect(response).to have_http_status(:ok) }
    end

    context 'when user is logged in and show other user data' do
      login_user
      before do
        get user_path(other_user)
      end

      it { expect(response).to redirect_to(user_path(User.last)) }
      it { expect(response).to have_http_status(:found) }
    end

    # Somebody who changes or loses their Telegram account would otherwise be stuck: the old chat
    # id still reads as "connected" while no message can reach it, so the offer has to stay up.
    describe 'the Telegram section' do
      let(:logged_user) { create(:user) }

      before { sign_in logged_user }

      context 'with no chat linked yet' do
        before { get user_path(logged_user) }

        it 'offers to connect' do
          expect(response.body).to include(I18n.t('users.profile.telegram_connect'))
        end
      end

      context 'with a chat already linked' do
        before do
          create(:user_profile, user: logged_user, tg_chat_id: 123_456, bot_enabled: true)
          get user_path(logged_user)
        end

        it 'still says the account is connected' do
          expect(response.body).to include(I18n.t('users.profile.telegram_connected'))
        end

        it 'offers to connect a different account' do
          expect(response.body).to include(I18n.t('users.profile.telegram_reconnect'))
        end

        it 'keeps the button reachable for the script, which finds it by class' do
          expect(response.body).to include('tg-connect-btn')
        end
      end

      # The window must be created in the click itself. Opened later, once the fetch has resolved,
      # the browser treats it as unsolicited and blocks it — which is how this button came to mint
      # a token server-side and then do nothing visible at all.
      describe 'the script behind the button' do
        before { get user_path(logged_user) }

        it 'opens the window before awaiting the response' do
          script = response.body[/addEventListener\('click'.*?\}\);/m]

          expect(script.index('window.open')).to be < script.index('fetch(')
        end

        it 'falls back to the current tab when the popup is refused' do
          expect(response.body).to include('window.location.href = data.url')
        end
      end
    end

    describe 'the Claude section' do
      let(:logged_user) { create(:user, :with_mcp) }
      let(:section) { response.parsed_body.at_css('.user-claude') }

      before { sign_in logged_user }

      it 'offers to create a token and hides the revoke button', :aggregate_failures do
        get user_path(logged_user)

        expect(section.at_css('.claude-token-create').text).to include(I18n.t('users.profile.claude_create'))
        expect(section.at_css('.claude-active')['hidden']).not_to be_nil
      end

      it 'offers to replace or revoke an existing token', :aggregate_failures do
        logged_user.regenerate_mcp_token!
        get user_path(logged_user)

        expect(section.at_css('.claude-token-create').text).to include(I18n.t('users.profile.claude_replace'))
        expect(section.at_css('.claude-active')['hidden']).to be_nil
      end

      it 'is absent while access is switched off' do
        logged_user.user_profile.update!(mcp_enabled: false)
        get user_path(logged_user)

        expect(section).to be_nil
      end

      it 'cannot be switched on by the manager' do
        logged_user.user_profile.update!(mcp_enabled: false)
        put user_path(logged_user), params: { mcp_enabled: true, user_profile: { mcp_enabled: true } }

        expect(logged_user.user_profile.reload.mcp_enabled).to be(false)
      end

      it 'cannot be allowed to change lineups through the profile update' do
        put user_path(logged_user), params: { mcp_write_enabled: true, user_profile: { mcp_write_enabled: true } }

        expect(logged_user.user_profile.reload.mcp_write_enabled).to be(false)
      end

      describe 'the switch for changing lineups' do
        let(:button) { section.at_css('.claude-write-btn') }
        let(:sent_value) { button.parent.at_css('input[name="write_enabled"]')['value'] }

        it 'shows that Claude only reads and offers to allow changes', :aggregate_failures do
          get user_path(logged_user)

          expect(section.text).to include(I18n.t('users.profile.claude_write_off'))
          expect([button['aria-label'], button['aria-checked'], sent_value])
            .to eq([I18n.t('users.profile.claude_write'), 'false', 'true'])
        end

        it 'shows that Claude may change lineups and offers to forbid it', :aggregate_failures do
          logged_user.user_profile.update!(mcp_write_enabled: true)
          get user_path(logged_user)

          expect(section.text).to include(I18n.t('users.profile.claude_write_on'))
          expect([button['aria-checked'], sent_value]).to eq(%w[true false])
        end
      end

      it 'gives every value its own copy button' do
        get user_path(logged_user)

        expect(section.css('.claude-value').map { |row| [row.at_css('input')['data-field'], row.css('button').size] })
          .to eq([['command', 1], ['url', 1], ['token', 1]])
      end
    end
  end

  describe 'GET #show_manager' do
    context 'when logged out' do
      before { get manager_path(other_user) }

      it { expect(response).to be_successful }
      it { expect(response).to render_template(:show_manager) }

      it 'does not show the settings button' do
        expect(response.body).not_to include(manager_settings_marker(other_user))
      end
    end

    context 'when viewing own manager page' do
      let(:logged_user) { create(:user) }

      before do
        sign_in logged_user
        get manager_path(logged_user)
      end

      it { expect(response).to be_successful }

      it 'shows the settings button linking to user settings' do
        expect(response.body).to include(manager_settings_marker(logged_user))
      end
    end

    context 'when viewing another manager page' do
      login_user

      before { get manager_path(other_user) }

      it 'does not show the settings button' do
        expect(response.body).not_to include(manager_settings_marker(other_user))
      end
    end

    context 'when the manager has results across teams' do
      let(:manager) { create(:user) }

      before do
        old_team = create(:team, user: manager) # smaller id
        new_team = create(:team, user: manager) # larger id
        create(:result, team: old_team, league: create(:league, name: 'Zoldleaguemarker'), created_at: 3.days.ago)
        create(:result, team: new_team, league: create(:league, name: 'Znewleaguemarker'), created_at: 1.day.ago)
        get manager_path(manager)
      end

      it 'orders results by created_at desc, not by team id' do
        expect(response.body.index('Znewleaguemarker')).to be < response.body.index('Zoldleaguemarker')
      end
    end

    context 'with multiple teams' do
      before do
        create(:team, user: other_user, human_name: 'Zmarknewteam', created_at: 1.day.ago)
        create(:team, user: other_user, human_name: 'Zmarkoldteam', created_at: 3.days.ago)
        get manager_path(other_user)
      end

      it 'lists team chips oldest first' do
        expect(response.body.index('Zmarkoldteam')).to be < response.body.index('Zmarknewteam')
      end
    end

    def manager_settings_marker(user)
      "href=\"#{user_path(user)}\""
    end
  end

  describe 'GET #edit' do
    before do
      get edit_user_path(other_user)
    end

    context 'when user is logged out' do
      it { expect(response).to redirect_to('/users/sign_in') }
      it { expect(response).to have_http_status(:found) }
    end

    context 'when user is logged in and show self edit page' do
      before do
        logged_user = create(:user)
        team = create(:team, user: logged_user)
        create(:tour, league: team.league)
        sign_in logged_user
        get edit_user_path(logged_user)
      end

      it { expect(response).to be_successful }
      it { expect(response).to render_template(:edit) }
      it { expect(response).to have_http_status(:ok) }
    end

    context 'when user is logged in and show other user edit page' do
      login_user
      before do
        get edit_user_path(other_user)
      end

      it { expect(response).to redirect_to(user_path(User.last)) }
      it { expect(response).to have_http_status(:found) }
    end
  end

  describe 'GET #edit_avatar' do
    before do
      get edit_avatar_user_path(other_user)
    end

    context 'when user is logged out' do
      it { expect(response).to redirect_to('/users/sign_in') }
      it { expect(response).to have_http_status(:found) }
    end

    context 'when user is logged in and show self edit avatar page' do
      before do
        logged_user = create(:user)
        team = create(:team, user: logged_user)
        create(:tour, league: team.league)
        sign_in logged_user
        get edit_avatar_user_path(logged_user)
      end

      it { expect(response).to be_successful }
      it { expect(response).to render_template(:edit_avatar) }
      it { expect(response).to have_http_status(:ok) }
    end

    context 'when user is logged in and show other user edit avatar page' do
      login_user
      before do
        get edit_avatar_user_path(other_user)
      end

      it { expect(response).to redirect_to(user_path(User.last)) }
      it { expect(response).to have_http_status(:found) }
    end
  end

  describe 'PUT/PATCH #update' do
    let(:params) { nil }

    before do
      patch user_path(other_user, params)
    end

    context 'when user is logged out' do
      it { expect(response).to redirect_to('/users/sign_in') }
      it { expect(response).to have_http_status(:found) }
    end

    context 'when user is logged in and updates self data' do
      let(:logged_user) { create(:user) }
      let(:name) { FFaker::Name.first_name }
      let(:params) { { name: name } }

      before do
        sign_in logged_user

        patch user_path(logged_user, params)
      end

      it { expect(response).to redirect_to(user_path) }
      it { expect(response).to have_http_status(:found) }

      it 'updates user name' do
        expect(logged_user.reload.name).to eq(name)
      end
    end

    context 'when user is logged in and updates data of another user' do
      let(:name) { FFaker::Name.first_name }
      let(:params) { { name: name } }
      let(:logged_user) { create(:user) }

      before do
        sign_in logged_user

        patch user_path(other_user, params)
      end

      it { expect(response).to have_http_status(:found) }
      it { expect(response).to redirect_to(user_path(logged_user)) }

      it 'does not update other user name' do
        expect(other_user.reload.name).not_to eq(name)
      end
    end
  end

  describe 'GET #new_name' do
    before do
      get new_name_user_path(other_user)
    end

    context 'when user is logged out' do
      it { expect(response).to redirect_to('/users/sign_in') }
      it { expect(response).to have_http_status(:found) }
    end

    context 'when user is logged in and show self new name page' do
      before do
        logged_user = create(:user)
        team = create(:team, user: logged_user)
        create(:tour, league: team.league)
        sign_in logged_user
        get new_name_user_path(logged_user)
      end

      it { expect(response).to be_successful }
      it { expect(response).to render_template(:new_name) }
      it { expect(response).to have_http_status(:ok) }
    end

    context 'when user is logged in and show other user new name page' do
      login_user
      before do
        get new_name_user_path(other_user)
      end

      it { expect(response).to redirect_to(user_path(User.last)) }
      it { expect(response).to have_http_status(:found) }
    end

    context 'when initial user is logged in and redirected to new name page' do
      let(:user) { create(:user, status: :initial) }

      before do
        sign_in user
        get new_avatar_user_path(user)
      end

      it { expect(response).to redirect_to(new_name_user_path(user)) }
      it { expect(response).to have_http_status(:found) }
    end
  end

  describe 'GET #new_avatar' do
    before do
      get new_avatar_user_path(other_user)
    end

    context 'when user is logged out' do
      it { expect(response).to redirect_to('/users/sign_in') }
      it { expect(response).to have_http_status(:found) }
    end

    context 'when user is logged in and show self new avatar page' do
      before do
        logged_user = create(:user)
        team = create(:team, user: logged_user)
        create(:tour, league: team.league)
        sign_in logged_user
        get new_avatar_user_path(logged_user)
      end

      it { expect(response).to be_successful }
      it { expect(response).to render_template(:new_avatar) }
      it { expect(response).to have_http_status(:ok) }
    end

    context 'when user is logged in and show other user new avatar page' do
      login_user
      before do
        get new_avatar_user_path(other_user)
      end

      it { expect(response).to redirect_to(user_path(User.last)) }
      it { expect(response).to have_http_status(:found) }
    end

    context 'when named user is logged in and redirected to new avatar page' do
      let(:user) { create(:user, status: :named) }

      before do
        sign_in user
        get new_name_user_path(user)
      end

      it { expect(response).to redirect_to(new_avatar_user_path(user)) }
      it { expect(response).to have_http_status(:found) }
    end

    context 'when with_avatar user is logged in' do
      let(:user) { create(:user, status: :with_avatar) }

      before do
        sign_in user
        get new_name_user_path(user)
      end

      it { expect(response).to redirect_to(site_config_user_path(user)) }
      it { expect(response).to have_http_status(:found) }
    end

    context 'when with_team user is logged in' do
      let(:user) { create(:user, status: :with_team) }

      before do
        sign_in user
        get new_name_user_path(user)
      end

      it { expect(response).to redirect_to(site_config_user_path(user)) }
      it { expect(response).to have_http_status(:found) }
    end
  end

  describe 'GET #site_config' do
    before do
      get site_config_user_path(other_user)
    end

    context 'when user is logged out' do
      it { expect(response).to redirect_to('/users/sign_in') }
      it { expect(response).to have_http_status(:found) }
    end

    context 'when with_avatar user views own site_config page' do
      before do
        logged_user = create(:user, status: :with_avatar)
        sign_in logged_user
        get site_config_user_path(logged_user)
      end

      it { expect(response).to be_successful }
      it { expect(response).to render_template(:site_config) }
      it { expect(response).to have_http_status(:ok) }
    end

    context 'when user is logged in and views other user site_config page' do
      login_user
      before do
        get site_config_user_path(other_user)
      end

      it { expect(response).to redirect_to(user_path(User.last)) }
      it { expect(response).to have_http_status(:found) }
    end
  end

  describe 'PUT #new_update' do
    let(:params) { nil }

    before do
      put new_update_user_path(other_user, params)
    end

    context 'when user is logged out' do
      it { expect(response).to redirect_to('/users/sign_in') }
      it { expect(response).to have_http_status(:found) }
    end

    context 'when initial user is logged in and updates self name' do
      let(:logged_user) { create(:user, name: '', status: :initial) }
      let(:name) { FFaker::Name.first_name }
      let(:params) { { name: name } }

      before do
        sign_in logged_user

        put new_update_user_path(logged_user, params)
      end

      it { expect(response).to redirect_to(new_avatar_user_path(logged_user)) }
      it { expect(response).to have_http_status(:found) }

      it 'updates user name' do
        expect(logged_user.reload.name).to eq(name)
      end

      it 'updates user status' do
        expect(logged_user.reload.status).to eq('named')
      end
    end

    context 'when initial user without profile is logged in and updates self name and tg_name' do
      let(:logged_user) { create(:user, name: '', status: :initial) }
      let(:name) { FFaker::Name.first_name }
      let(:tg_name) { FFaker::Name.first_name }
      let(:params) { { name: name, tg_name: tg_name } }

      before do
        sign_in logged_user

        put new_update_user_path(logged_user, params)
      end

      it { expect(response).to redirect_to(new_avatar_user_path(logged_user)) }
      it { expect(response).to have_http_status(:found) }

      it 'updates user name' do
        expect(logged_user.reload.name).to eq(name)
      end

      it 'updates user status' do
        expect(logged_user.reload.status).to eq('named')
      end
    end

    context 'when initial user with profile is logged in and updates self name and tg_name' do
      let(:logged_user) { create(:user, :with_profile, name: '', status: :initial) }
      let(:name) { FFaker::Name.first_name }
      let(:tg_name) { FFaker::Name.first_name }
      let(:params) { { name: name, tg_name: tg_name } }

      before do
        sign_in logged_user

        put new_update_user_path(logged_user, params)
      end

      it { expect(response).to redirect_to(new_avatar_user_path(logged_user)) }
      it { expect(response).to have_http_status(:found) }

      it 'updates user name' do
        expect(logged_user.reload.name).to eq(name)
      end

      it 'updates user status' do
        expect(logged_user.reload.status).to eq('named')
      end

      it 'updates user profile name' do
        expect(logged_user.reload.user_profile.tg_name).to eq(tg_name)
      end
    end

    context 'when initial user is logged in and updates self avatar' do
      let(:logged_user) { create(:user, name: '', status: :initial) }
      let(:avatar) { '3' }
      let(:params) { { avatar: avatar } }

      before do
        sign_in logged_user

        put new_update_user_path(logged_user, params)
      end

      it { expect(response).to redirect_to(new_name_user_path(logged_user)) }
      it { expect(response).to have_http_status(:found) }

      it 'does not update avatar' do
        expect(logged_user.reload.avatar).to eq(logged_user.avatar)
      end
    end

    context 'when named user is logged in and updates self name' do
      let(:logged_user) { create(:user, status: :named) }
      let(:name) { FFaker::Name.first_name }
      let(:params) { { name: name } }

      before do
        sign_in logged_user

        put new_update_user_path(logged_user, params)
      end

      it { expect(response).to redirect_to(new_avatar_user_path(logged_user)) }
      it { expect(response).to have_http_status(:found) }

      it 'does not update user name' do
        expect(logged_user.reload.name).to eq(logged_user.name)
      end
    end

    context 'when named user is logged in and updates self avatar' do
      let(:logged_user) { create(:user, status: :named) }
      let(:avatar) { '3' }
      let(:params) { { avatar: avatar } }

      before do
        sign_in logged_user

        put new_update_user_path(logged_user, params)
      end

      it { expect(response).to redirect_to(site_config_user_path(logged_user)) }
      it { expect(response).to have_http_status(:found) }

      it 'updates user avatar' do
        expect(logged_user.reload.avatar).to eq(avatar)
      end

      it 'updates user status' do
        expect(logged_user.reload.status).to eq('with_avatar')
      end
    end

    context 'when with_avatar user is logged in and submits site_config' do
      let(:logged_user) { create(:user, status: :with_avatar) }
      let(:params) { { locale: 'ua', time_zone: 'Kyiv' } }

      before do
        sign_in logged_user
        put new_update_user_path(logged_user, params)
      end

      it { expect(response).to redirect_to(joins_path) }
      it { expect(response).to have_http_status(:found) }

      it 'updates user locale' do
        expect(logged_user.reload.locale).to eq('ua')
      end

      it 'updates user time_zone' do
        expect(logged_user.reload.time_zone).to eq('Kyiv')
      end

      it 'sets status to configured' do
        expect(logged_user.reload.status).to eq('configured')
      end
    end

    context 'when user is logged in and updates other user data' do
      let(:name) { FFaker::Name.first_name }
      let(:params) { { name: name } }
      let(:logged_user) { create(:user) }

      before do
        sign_in logged_user

        put new_update_user_path(other_user, params)
      end

      it { expect(response).to have_http_status(:found) }
      it { expect(response).to redirect_to(user_path(logged_user)) }

      it 'does not update other user name' do
        expect(other_user.reload.name).not_to eq(name)
      end
    end
  end

  describe 'POST #telegram_connect' do
    context 'when user is logged out' do
      before { post telegram_connect_user_path(other_user) }

      it { expect(response).to redirect_to('/users/sign_in') }
      it { expect(response).to have_http_status(:found) }
    end

    context 'when user is logged in and connects own account' do
      let(:logged_user) { create(:user, :with_profile) }

      before do
        sign_in logged_user
        post telegram_connect_user_path(logged_user)
      end

      it { expect(response).to have_http_status(:ok) }

      it 'returns a Telegram deep link URL' do
        expect(response.parsed_body['url']).to match(%r{t\.me/mantra_prod_bot\?start=\w+})
      end

      it 'sets tg_connect_token on the user profile' do
        expect(logged_user.user_profile.reload.tg_connect_token).to be_present
      end

      it 'sets tg_connect_expires_at on the user profile' do
        expect(logged_user.user_profile.reload.tg_connect_expires_at).to be > Time.current
      end
    end

    context 'when user is logged in without a profile' do
      let(:logged_user) { create(:user) }

      before do
        sign_in logged_user
        post telegram_connect_user_path(logged_user)
      end

      it 'creates a user profile' do
        expect(logged_user.reload.user_profile).to be_present
      end

      it 'returns a Telegram deep link URL' do
        expect(response.parsed_body['url']).to match(%r{t\.me/mantra_prod_bot\?start=\w+})
      end
    end

    context 'when user is logged in and tries to connect another user' do
      let(:logged_user) { create(:user) }

      before do
        sign_in logged_user
        post telegram_connect_user_path(other_user)
      end

      it { expect(response).to redirect_to(user_path(logged_user)) }
      it { expect(response).to have_http_status(:found) }
    end
  end

  describe 'GET #manager' do
    let(:user) { create(:user) }

    before do
      get manager_path(user)
    end

    it { expect(response).to be_successful }
    it { expect(response).to render_template(:show_manager) }
    it { expect(response).to have_http_status(:ok) }
  end
end
