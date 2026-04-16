class CreateChatbotDocuments < ActiveRecord::Migration[8.1]
  def change
    create_table :chatbot_documents do |t|
      t.references :ai_agent, null: true, foreign_key: true
      t.references :knowledge_base, null: true, foreign_key: false
      t.string :filename, null: false
      t.text :content_text, null: false
      t.integer :file_size_bytes, null: false
      t.string :content_checksum
      t.integer :extraction_status, null: false, default: 0
      t.jsonb :metadata, null: false, default: {}

      t.timestamps
    end

    add_index :chatbot_documents, [ :knowledge_base_id, :content_checksum ], unique: true, where: "content_checksum IS NOT NULL", name: "idx_chatbot_documents_on_kb_and_checksum"
    add_check_constraint :chatbot_documents, "file_size_bytes <= 5242880", name: "chatbot_documents_max_file_size"
    add_check_constraint :chatbot_documents, "octet_length(content_text) <= 5242880", name: "chatbot_documents_max_content_size"
  end
end
