class CreateUsageEvents < ActiveRecord::Migration[8.1]
  def change
    create_table :usage_events do |t|
      t.references :ai_agent, null: false, foreign_key: true
      t.references :conversation, foreign_key: true
      t.string :provider, null: false
      t.string :model, null: false
      t.string :source_channel, null: false
      t.integer :input_tokens, null: false, default: 0
      t.integer :output_tokens, null: false, default: 0
      t.integer :embedding_tokens, null: false, default: 0
      t.integer :total_tokens, null: false, default: 0
      t.datetime :occurred_at, null: false

      t.timestamps
    end

    add_index :usage_events, [ :ai_agent_id, :occurred_at ]
  end
end
