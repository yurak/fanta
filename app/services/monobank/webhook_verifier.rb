module Monobank
  # X-Sign is an ECDSA signature of the RAW request body. The bank may rotate its key, so a mismatch
  # refetches it, but at most once a minute: the endpoint is public, and forged calls must not turn
  # into a stream of requests to the bank.
  class WebhookVerifier < ApplicationService
    KEY_CACHE = 'monobank/public_key'.freeze
    REFETCH_CACHE = 'monobank/public_key_refetched'.freeze
    REFETCH_INTERVAL = 1.minute

    attr_reader :body, :signature

    def initialize(body, signature)
      @body = body
      @signature = signature.to_s
    end

    def call
      return false if signature.blank?

      cached = Rails.cache.read(KEY_CACHE)
      return true if cached && valid?(cached)

      fresh = refetch_key
      fresh.present? && valid?(fresh)
    end

    private

    def refetch_key
      return unless Rails.cache.write(REFETCH_CACHE, true, expires_in: REFETCH_INTERVAL, unless_exist: true)

      Client.new.public_key.tap { |key| Rails.cache.write(KEY_CACHE, key) }
    rescue Error => e
      Rails.logger.error("[monobank] public key: #{e.message}")
      nil
    end

    def valid?(key)
      OpenSSL::PKey.read(Base64.decode64(key)).verify('SHA256', Base64.decode64(signature), body)
    rescue OpenSSL::PKey::PKeyError
      false
    end
  end
end
