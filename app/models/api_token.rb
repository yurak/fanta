class ApiToken < ApplicationRecord
  IDLE_LIFETIME = 90.days
  TOUCH_INTERVAL = 1.hour
  NAME_LENGTH = (1..50)
  DETAIL_LENGTH = (1..40)

  belongs_to :user

  validates :digest, presence: true, uniqueness: true

  normalizes :name, with: ->(value) { value.strip.first(NAME_LENGTH.max).presence }
  normalizes :platform, with: ->(value) { value.strip.downcase.first(DETAIL_LENGTH.max).presence }
  normalizes :os_version, :app_version, with: ->(value) { value.strip.first(DETAIL_LENGTH.max).presence }

  scope :live, -> { where(expires_at: Time.current..) }
  scope :recent, -> { order(Arel.sql('last_used_at DESC NULLS LAST, created_at DESC')) }

  class << self
    def issue!(user, name: nil, platform: nil, os_version: nil, app_version: nil)
      token = SecureRandom.urlsafe_base64(32)
      create!(user: user, name: name, platform: platform, os_version: os_version,
              app_version: app_version, digest: digest_for(token),
              expires_at: IDLE_LIFETIME.from_now)

      token
    end

    def locate(token)
      return if token.blank?

      live.find_by(digest: digest_for(token))
    end

    def authenticate(token)
      locate(token)&.tap(&:touch_usage)
    end

    def digest_for(token)
      Digest::SHA256.hexdigest(token)
    end
  end

  def expired?
    expires_at.past?
  end

  def touch_usage
    return if last_used_at && last_used_at > TOUCH_INTERVAL.ago

    update_columns(last_used_at: Time.current, # rubocop:disable Rails/SkipsModelValidations
                   expires_at: IDLE_LIFETIME.from_now)
  end
end
