class CreateAiAgents < ActiveRecord::Migration[8.1]
  def change
    create_table :ai_agents do |t|
      t.references :workspace, null: false, foreign_key: true
      t.string :name, null: false
      t.string :slug, null: false
      t.text :description
      t.integer :status, null: false, default: 0
      t.string :ai_provider
      t.string :ai_model
      t.integer :logging_mode, null: false, default: 0
      t.references :knowledge_base, foreign_key: false
      t.bigint :active_version_id
      t.bigint :published_version_id

      t.timestamps
    end

    add_index :ai_agents, [ :workspace_id, :slug ], unique: true
    add_index :ai_agents, :active_version_id
    add_index :ai_agents, :published_version_id
  end
end
