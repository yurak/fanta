class CreateAssistantCalls < ActiveRecord::Migration[8.1]
  def change
    create_table :assistant_calls do |t|
      t.references :assistant_question, null: false, foreign_key: true
      t.string :model
      t.string :message_id
      t.string :stop_reason
      t.string :error
      t.integer :input_tokens, null: false, default: 0
      t.integer :output_tokens, null: false, default: 0
      t.decimal :cost, precision: 10, scale: 6
      t.integer :duration_ms, null: false, default: 0
      t.text :system, null: false
      t.text :prompt, null: false
      t.text :response

      t.timestamps
    end
  end
end
