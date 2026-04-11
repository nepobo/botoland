class CreateAiAgentConnections < ActiveRecord::Migration[8.1]
  def change
    create_table :ai_agent_connections do |t|
      t.string :provider_key, null: false
      t.string :name, null: false
      t.string :default_model
      t.text :api_key
      t.jsonb :settings, null: false, default: {}
      t.boolean :active, null: false, default: true
      t.boolean :blocked, null: false, default: false
      t.integer :last_test_status, null: false, default: 0
      t.datetime :last_tested_at
      t.text :last_test_error

      t.timestamps
    end

    add_index :ai_agent_connections, :provider_key, unique: true
  end
end
