# monobank internet acquiring: https://api.monobank.ua/docs/acquiring.html
#
# The token is the launch switch: without it no application is charged and managers see the old
# Telegram screen. Keep it in credentials, never in .env, which is tracked by git.
module Monobank
  class Error < StandardError; end

  def self.token
    Rails.application.credentials.dig(Rails.env.to_sym, :monobank, :token).presence || ENV['MONOBANK_TOKEN'].presence
  end

  def self.enabled?
    token.present?
  end
end
