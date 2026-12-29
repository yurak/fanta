class AddNavPositionToTeams < ActiveRecord::Migration[8.1]
  def change
    add_column :teams, :nav_position, :integer
  end
end
