class EnablePgvectorAndCreateChatbotDocumentChunks < ActiveRecord::Migration[8.1]
  def change
    enable_extension "vector" unless extension_enabled?("vector")

    create_table :chatbot_document_chunks do |t|
      t.references :chatbot_document, null: false, foreign_key: true
      t.integer :position, null: false
      t.text :content, null: false
      t.string :embedding_model
      t.integer :embedding_dimension
      t.column :embedding, "vector(1536)"

      t.timestamps
    end

    add_index :chatbot_document_chunks, [ :chatbot_document_id, :position ], unique: true, name: "idx_document_chunks_on_document_and_position"
    add_foreign_key :ai_agents, :chatbot_versions, column: :active_version_id
    add_foreign_key :ai_agents, :chatbot_versions, column: :published_version_id
  end
end
