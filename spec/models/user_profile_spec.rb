RSpec.describe UserProfile do
  subject(:user_profile) { create(:user_profile) }

  describe 'Associations' do
    it { is_expected.to belong_to(:user) }
  end

  describe 'closing MCP access' do
    subject(:profile) { create(:user_profile, user: user, mcp_enabled: true, mcp_write_enabled: true) }

    let(:user) { create(:user) }

    before { user.regenerate_mcp_token! }

    # A token that survives the admin closing access is a leaked token waiting for access to be
    # reopened, and a write permission that survives it is consent the manager never gave twice.
    it 'deletes the token' do
      expect { profile.update!(mcp_enabled: false) }.to change { user.reload.mcp_token_digest }.to(nil)
    end

    it 'switches writing off' do
      expect { profile.update!(mcp_enabled: false) }.to change { profile.reload.mcp_write_enabled }.to(false)
    end

    it 'leaves the token alone while access stays open' do
      expect { profile.update!(mcp_write_enabled: false) }.not_to(change { user.reload.mcp_token_digest })
    end

    it 'leaves the token alone when access is opened' do
      profile.update!(mcp_enabled: false)
      user.regenerate_mcp_token!

      expect { profile.update!(mcp_enabled: true) }.not_to(change { user.reload.mcp_token_digest })
    end
  end
end
