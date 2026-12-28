class CreatePlayerAbsences < ActiveRecord::Migration[8.1]
  def change
    create_table :player_absences do |t|
      t.references :player, null: false, foreign_key: true, index: false
      t.references :tournament, null: false, foreign_key: true
      t.integer :kind, null: false, default: 0
      t.string :expected_return, null: false, default: ''

      t.timestamps

      t.index %i[player_id tournament_id], unique: true
    end

    add_column :tournament_matches, :absences_checked_at, :datetime
  end
end
