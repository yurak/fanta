class AddUniqueIndexToLineups < ActiveRecord::Migration[8.1]
  def change
    remove_index :lineups, :team_id
    add_index :lineups, %i[team_id tour_id], unique: true
  end
end
