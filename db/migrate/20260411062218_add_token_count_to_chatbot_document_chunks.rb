class AddTokenCountToChatbotDocumentChunks < ActiveRecord::Migration[8.1]
  def change
    add_column :chatbot_document_chunks, :token_count, :integer, null: false, default: 0
  end
end
