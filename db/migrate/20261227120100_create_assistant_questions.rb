class CreateAssistantQuestions < ActiveRecord::Migration[8.1]
  def change
    create_table :assistant_questions do |t|
      t.references :team, null: false, foreign_key: true, index: false
      t.references :user, null: false, foreign_key: true
      t.references :tour, null: false, foreign_key: true
      t.text :question, null: false
      t.integer :status, null: false, default: 0
      t.text :reply
      t.string :formation
      t.jsonb :lineup, null: false, default: []
      t.jsonb :risks, null: false, default: []
      t.boolean :lineup_rejected, null: false, default: false
      t.string :error
      t.string :model
      t.integer :input_tokens, null: false, default: 0
      t.integer :output_tokens, null: false, default: 0

      t.timestamps

      t.index %i[team_id tour_id created_at], name: 'index_assistant_questions_on_team_tour_created_at'
    end
  end
end
