class AddMetadataToChatbotDocuments < ActiveRecord::Migration[8.1]
  def change
    add_column :chatbot_documents, :metadata, :jsonb, null: false, default: {}
  end
end
