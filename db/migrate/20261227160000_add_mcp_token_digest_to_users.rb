class AddMcpTokenDigestToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :mcp_token_digest, :string
    add_index :users, :mcp_token_digest, unique: true
  end
end
