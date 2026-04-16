class CreateChatbotVersions < ActiveRecord::Migration[8.1]
  def change
    create_table :chatbot_versions do |t|
      t.references :ai_agent, null: false, foreign_key: true
      t.integer :version_number, null: false
      t.text :system_prompt, null: false, default: ""
      t.jsonb :model_settings, null: false, default: {}
      t.references :knowledge_base_revision, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.string :change_reason, null: false
      t.boolean :active, null: false, default: false
      t.boolean :published, null: false, default: false

      t.timestamps
    end

    add_index :chatbot_versions, [ :ai_agent_id, :version_number ], unique: true
  end
end
