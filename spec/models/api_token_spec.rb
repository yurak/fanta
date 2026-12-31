RSpec.describe ApiToken do
  let(:user) { create(:user) }

  describe '.issue!' do
    it 'returns the raw token and stores only its digest' do
      token = described_class.issue!(user)

      expect(described_class.last).to have_attributes(
        user: user, digest: Digest::SHA256.hexdigest(token)
      )
    end

    it 'never stores the token itself' do
      token = described_class.issue!(user)

      expect(described_class.where(digest: token)).to be_empty
    end

    it 'gives every token a different value' do
      expect(described_class.issue!(user)).not_to eq(described_class.issue!(user))
    end

    it 'dates the token to the idle lifetime' do
      freeze_time do
        described_class.issue!(user)

        expect(described_class.last.expires_at).to eq(described_class::IDLE_LIFETIME.from_now)
      end
    end

    # The device name comes from the app and is shown back in the account settings, so it is
    # trimmed to fit rather than refused -- a phone model long enough to overflow the column is
    # not a reason to fail a sign-in.
    it 'trims a device name that does not fit' do
      described_class.issue!(user, name: 'x' * 80)

      expect(described_class.last.name.length).to eq(described_class::NAME_LENGTH.max)
    end

    it 'stores no name when the app sends a blank one' do
      described_class.issue!(user, name: '   ')

      expect(described_class.last.name).to be_nil
    end

    # What the three are for: which app build a bug report came from, and when the minimum OS can
    # safely be raised. They are telemetry, so a surprising value is trimmed and kept rather than
    # allowed to fail the sign-in.
    it 'records the client the token was issued to' do
      described_class.issue!(user, platform: 'Android', os_version: '14', app_version: '1.4.2')

      expect(described_class.last).to have_attributes(
        platform: 'android', os_version: '14', app_version: '1.4.2'
      )
    end

    it 'trims a client detail that does not fit rather than refusing the sign-in' do
      described_class.issue!(user, os_version: 'x' * 90)

      expect(described_class.last.os_version.length).to eq(described_class::DETAIL_LENGTH.max)
    end

    it 'leaves the columns empty when the app reports nothing' do
      described_class.issue!(user)

      expect(described_class.last).to have_attributes(
        platform: nil, os_version: nil, app_version: nil
      )
    end
  end

  describe '.authenticate' do
    let!(:token) { described_class.issue!(user) }

    it 'finds the token behind the digest' do
      expect(described_class.authenticate(token).user).to eq(user)
    end

    it 'refuses a token that was never issued' do
      expect(described_class.authenticate('not-a-token')).to be_nil
    end

    it 'refuses a blank token' do
      expect(described_class.authenticate(nil)).to be_nil
    end

    it 'refuses a token that has gone idle for too long' do
      travel_to(described_class::IDLE_LIFETIME.from_now + 1.day) do
        expect(described_class.authenticate(token)).to be_nil
      end
    end

    it 'slides the expiry forward on use' do
      travel_to(30.days.from_now) do
        described_class.authenticate(token)

        expect(described_class.last.expires_at).to eq(described_class::IDLE_LIFETIME.from_now)
      end
    end

    it 'records when the token was last used' do
      freeze_time do
        described_class.authenticate(token)

        expect(described_class.last.last_used_at).to eq(Time.current)
      end
    end

    # Every API request carries the token, so writing the timestamp on each one would turn a read
    # into a write. The expiry only has to be accurate to within the touch interval.
    it 'does not write again while the recorded use is still recent' do
      described_class.authenticate(token)

      expect { described_class.authenticate(token) }.not_to(change { described_class.last.updated_at })
    end
  end

  describe 'when the password changes' do
    before { described_class.issue!(user) }

    it 'revokes every token of that user' do
      user.update!(password: 'a-brand-new-password', password_confirmation: 'a-brand-new-password')

      expect(user.api_tokens).to be_empty
    end

    it 'leaves other users alone' do
      other = create(:user)
      described_class.issue!(other)

      user.update!(password: 'a-brand-new-password', password_confirmation: 'a-brand-new-password')

      expect(other.api_tokens.count).to eq(1)
    end

    it 'keeps the tokens when something else about the user changes' do
      user.update!(time_zone: 'Kyiv')

      expect(user.api_tokens.count).to eq(1)
    end
  end
end
