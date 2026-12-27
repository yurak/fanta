class CreateJoinPayments < ActiveRecord::Migration[8.1]
  # What the fees page has been quoting. Tournaments left out have no published price, and a blank
  # price means "no online payment".
  PRICES = {
    600 => %w[england italy germany spain],
    500 => %w[france britain netherlands belgium portugal usa poland brazil turkey england_3 saudi europe]
  }.freeze

  def up
    add_column :tournaments, :subscription_price, :integer

    create_table :join_charges do |t|
      t.references :join, null: false, foreign_key: true, index: { unique: true }
      t.integer :base_amount, null: false
      t.integer :amount, null: false
      t.integer :discount_kind, null: false, default: 0
      t.integer :discount_percent, null: false, default: 0
      t.integer :status, null: false, default: 0
      t.boolean :paid_manually, null: false, default: false
      t.datetime :paid_at
      t.timestamps
    end

    create_table :join_payments do |t|
      t.references :join_charge, null: false, foreign_key: true
      t.string :invoice_id, null: false, index: { unique: true }
      t.string :page_url, null: false
      t.integer :amount, null: false
      t.integer :status, null: false, default: 0, index: true
      t.datetime :expires_at, null: false
      t.datetime :bank_modified_at
      t.string :failure_reason
      t.timestamps
    end

    PRICES.each do |price, codes|
      list = codes.map { |code| connection.quote(code) }.join(', ')
      execute "UPDATE tournaments SET subscription_price = #{price} WHERE code IN (#{list})"
    end
  end

  def down
    drop_table :join_payments
    drop_table :join_charges
    remove_column :tournaments, :subscription_price
  end
end
