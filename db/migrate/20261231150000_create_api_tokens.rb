class CreateApiTokens < ActiveRecord::Migration[8.1]
  def change
    create_table :api_tokens do |t|
      t.references :user, null: false, foreign_key: true
      t.string :digest, null: false
      t.string :name
      t.string :platform
      t.string :os_version
      t.string :app_version
      t.datetime :last_used_at
      t.datetime :expires_at, null: false

      t.timestamps
    end

    add_index :api_tokens, :digest, unique: true
    add_index :api_tokens, :expires_at
  end
end
