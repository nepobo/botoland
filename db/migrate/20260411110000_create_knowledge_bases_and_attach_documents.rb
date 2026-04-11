require "set"

class CreateKnowledgeBasesAndAttachDocuments < ActiveRecord::Migration[8.1]
  class MigrationWorkspace < ApplicationRecord
    self.table_name = "workspaces"
  end

  class MigrationChatbot < ApplicationRecord
    self.table_name = "chatbots"
  end

  class MigrationChatbotDocument < ApplicationRecord
    self.table_name = "chatbot_documents"
  end

  class MigrationKnowledgeBase < ApplicationRecord
    self.table_name = "knowledge_bases"
  end

  def up
    create_table :knowledge_bases do |t|
      t.references :workspace, null: false, foreign_key: true
      t.string :name, null: false
      t.string :slug, null: false
      t.text :description
      t.timestamps
    end

    add_index :knowledge_bases, [:workspace_id, :slug], unique: true

    add_reference :chatbots, :knowledge_base, foreign_key: true
    add_reference :chatbot_documents, :knowledge_base, foreign_key: true

    remove_index :chatbot_documents, name: "idx_chatbot_documents_on_bot_and_checksum"
    add_index :chatbot_documents,
              [:knowledge_base_id, :content_checksum],
              unique: true,
              where: "(content_checksum IS NOT NULL)",
              name: "idx_chatbot_documents_on_kb_and_checksum"

    change_column_null :chatbot_documents, :chatbot_id, true

    backfill_knowledge_bases!

    change_column_null :chatbot_documents, :knowledge_base_id, false
  end

  def down
    assign_documents_back_to_chatbots!

    change_column_null :chatbot_documents, :knowledge_base_id, true
    change_column_null :chatbot_documents, :chatbot_id, false

    remove_index :chatbot_documents, name: "idx_chatbot_documents_on_kb_and_checksum"
    add_index :chatbot_documents,
              [:chatbot_id, :content_checksum],
              unique: true,
              where: "(content_checksum IS NOT NULL)",
              name: "idx_chatbot_documents_on_bot_and_checksum"

    remove_reference :chatbot_documents, :knowledge_base, foreign_key: true
    remove_reference :chatbots, :knowledge_base, foreign_key: true

    drop_table :knowledge_bases
  end

  private

  def backfill_knowledge_bases!
    MigrationChatbot.reset_column_information
    MigrationChatbotDocument.reset_column_information
    MigrationKnowledgeBase.reset_column_information

    used_slugs = Hash.new { |hash, key| hash[key] = Set.new }

    MigrationWorkspace.find_each do |workspace|
      MigrationChatbot.where(workspace_id: workspace.id).find_each do |chatbot|
        next unless MigrationChatbotDocument.where(chatbot_id: chatbot.id).exists?

        slug = unique_slug(chatbot_slug_source(chatbot), workspace.id, used_slugs[workspace.id])
        knowledge_base = MigrationKnowledgeBase.create!(
          workspace_id: workspace.id,
          name: "#{chatbot.name} Knowledge Base",
          slug: slug,
          description: "Imported from chatbot #{chatbot.name}"
        )

        chatbot.update_columns(knowledge_base_id: knowledge_base.id)
        MigrationChatbotDocument.where(chatbot_id: chatbot.id).update_all(knowledge_base_id: knowledge_base.id)
      end
    end
  end

  def assign_documents_back_to_chatbots!
    MigrationKnowledgeBase.reset_column_information
    MigrationChatbot.reset_column_information
    MigrationChatbotDocument.reset_column_information

    MigrationKnowledgeBase.find_each do |knowledge_base|
      chatbot_id = MigrationChatbot.where(knowledge_base_id: knowledge_base.id).pick(:id)
      next unless chatbot_id

      MigrationChatbotDocument.where(knowledge_base_id: knowledge_base.id, chatbot_id: nil).update_all(chatbot_id: chatbot_id)
    end
  end

  def chatbot_slug_source(chatbot)
    chatbot.slug.presence || chatbot.name.to_s.parameterize.presence || "knowledge-base"
  end

  def unique_slug(base_slug, workspace_id, used_slugs)
    base = base_slug.to_s.parameterize.presence || "knowledge-base"
    candidate = base
    suffix = 2

    while used_slugs.include?(candidate) || MigrationKnowledgeBase.where(workspace_id: workspace_id, slug: candidate).exists?
      candidate = "#{base}-#{suffix}"
      suffix += 1
    end

    used_slugs << candidate
    candidate
  end
end
