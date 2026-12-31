RSpec.describe 'McpTokens' do
  let(:user) { create(:user, :with_mcp) }

  describe 'POST /mcp_token' do
    it 'sends a visitor to sign in' do
      post mcp_token_path

      expect(response).to redirect_to('/users/sign_in')
    end

    context 'when logged in' do
      before do
        sign_in user
        host! 'localhost:3355'
      end

      it 'returns a token that belongs to the user' do
        post mcp_token_path

        expect(User.for_mcp_token(response.parsed_body['token'])).to eq(user)
      end

      it 'returns the address of this very server' do
        post mcp_token_path

        expect(response.parsed_body['url']).to eq('http://localhost:3355/mcp')
      end

      it 'returns a command that is ready to paste' do
        post mcp_token_path

        expect(response.parsed_body['command'])
          .to eq('claude mcp add --scope user --transport http mantrafootball http://localhost:3355/mcp ' \
                 "--header \"Authorization: Bearer #{response.parsed_body['token']}\"")
      end

      it 'keeps the token out of caches' do
        post mcp_token_path

        expect(response.headers['Cache-Control']).to include('no-store')
      end

      it 'replaces the previous token' do
        old_token = user.regenerate_mcp_token!
        post mcp_token_path

        expect(User.for_mcp_token(old_token)).to be_nil
      end
    end

    context 'when access is switched off' do
      let(:user) { create(:user, :with_profile) }

      before { sign_in user }

      it 'issues no token', :aggregate_failures do
        post mcp_token_path

        expect(response).to have_http_status(:forbidden)
        expect(user.reload.mcp_token_digest).to be_nil
      end
    end

    context 'when the environment is served over https' do
      before do
        allow(Rails.application.routes).to receive(:default_url_options)
          .and_return({ host: 'mantrafootball.org', protocol: 'https' })
        sign_in user
        host! 'mantrafootball.org'
      end

      it 'gives an https address' do
        post '/mcp_token'

        expect(response.parsed_body['url']).to eq('https://mantrafootball.org/mcp')
      end
    end
  end

  describe 'PATCH /mcp_token' do
    let(:profile) { user.user_profile }

    it 'sends a visitor to sign in' do
      patch mcp_token_path, params: { write_enabled: true }

      expect(response).to redirect_to('/users/sign_in')
    end

    context 'when logged in' do
      before { sign_in user }

      it 'allows changes and returns to the profile', :aggregate_failures do
        patch mcp_token_path, params: { write_enabled: 'true' }

        expect(profile.reload.mcp_write_enabled).to be(true)
        expect(response).to redirect_to(user_path(user))
      end

      it 'takes the permission back' do
        profile.update!(mcp_write_enabled: true)
        patch mcp_token_path, params: { write_enabled: 'false' }

        expect(profile.reload.mcp_write_enabled).to be(false)
      end

      it 'reads a missing or blank value as off', :aggregate_failures do
        [{}, { write_enabled: '' }].each do |params|
          profile.update!(mcp_write_enabled: true)
          patch mcp_token_path, params: params

          expect(profile.reload.mcp_write_enabled).to be(false)
        end
      end

      it 'changes nothing else in the profile' do
        patch mcp_token_path, params: { write_enabled: 'true', mcp_enabled: 'false', bot_enabled: 'true' }

        expect(profile.reload).to have_attributes(mcp_enabled: true, bot_enabled: false)
      end
    end

    context 'when access is switched off' do
      let(:user) { create(:user, :with_profile) }

      before { sign_in user }

      it 'allows nothing', :aggregate_failures do
        patch mcp_token_path, params: { write_enabled: 'true' }

        expect(response).to have_http_status(:forbidden)
        expect(profile.reload.mcp_write_enabled).to be(false)
      end
    end
  end

  describe 'DELETE /mcp_token' do
    it 'revokes the token and returns to the profile', :aggregate_failures do
      token = user.regenerate_mcp_token!
      sign_in user
      delete mcp_token_path

      expect(User.for_mcp_token(token)).to be_nil
      expect(response).to redirect_to(user_path(user))
    end

    it "leaves another manager's token alone" do
      other = create(:user)
      token = other.regenerate_mcp_token!
      sign_in user
      delete mcp_token_path

      expect(User.for_mcp_token(token)).to eq(other)
    end
  end
end
