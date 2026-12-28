class AddMcpWriteEnabledToUserProfiles < ActiveRecord::Migration[8.1]
  def change
    add_column :user_profiles, :mcp_write_enabled, :boolean, default: false, null: false
  end
end
