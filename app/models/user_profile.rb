class UserProfile < ApplicationRecord
  belongs_to :user

  before_update :close_mcp_connection, if: -> { mcp_enabled_changed?(to: false) }

  private

  def close_mcp_connection
    self.mcp_write_enabled = false
    user.revoke_mcp_token!
  end
end
