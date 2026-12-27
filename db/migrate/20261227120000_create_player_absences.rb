class CreatePlayerAbsences < ActiveRecord::Migration[8.1]
  def change
    create_table :player_absences do |t|
      t.references :player, null: false, foreign_key: true, index: { unique: true }
      t.integer :kind, null: false, default: 0
      t.string :expected_return, null: false, default: ''

      t.timestamps
    end
  end
end
