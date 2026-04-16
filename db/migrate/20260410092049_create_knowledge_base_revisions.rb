class CreateKnowledgeBaseRevisions < ActiveRecord::Migration[8.1]
  def change
    create_table :knowledge_base_revisions do |t|
      t.references :ai_agent, null: false, foreign_key: true
      t.integer :version_number, null: false
      t.jsonb :source_state, null: false, default: {}
      t.integer :status, null: false, default: 0

      t.timestamps
    end

    add_index :knowledge_base_revisions, [ :ai_agent_id, :version_number ], unique: true, name: "idx_kb_revisions_on_chatbot_version"
  end
end
