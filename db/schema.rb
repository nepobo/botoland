# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_04_11_123000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"
  enable_extension "vector"

  create_table "ai_agent_connections", force: :cascade do |t|
    t.boolean "active", default: true, null: false
    t.boolean "blocked", default: false, null: false
    t.datetime "created_at", null: false
    t.string "default_model"
    t.text "last_test_error"
    t.integer "last_test_status", default: 0, null: false
    t.datetime "last_tested_at"
    t.string "name", null: false
    t.string "provider_key", null: false
    t.jsonb "settings", default: {}, null: false
    t.datetime "updated_at", null: false
    t.index ["provider_key"], name: "index_ai_agent_connections_on_provider_key", unique: true
  end

  create_table "ai_agents", force: :cascade do |t|
    t.bigint "active_version_id"
    t.string "ai_model"
    t.string "ai_provider"
    t.datetime "created_at", null: false
    t.text "description"
    t.bigint "knowledge_base_id"
    t.integer "logging_mode", default: 0, null: false
    t.string "name", null: false
    t.bigint "published_version_id"
    t.string "slug", null: false
    t.integer "status", default: 0, null: false
    t.datetime "updated_at", null: false
    t.bigint "workspace_id", null: false
    t.index ["active_version_id"], name: "index_ai_agents_on_active_version_id"
    t.index ["knowledge_base_id"], name: "index_ai_agents_on_knowledge_base_id"
    t.index ["published_version_id"], name: "index_ai_agents_on_published_version_id"
    t.index ["workspace_id", "slug"], name: "index_ai_agents_on_workspace_id_and_slug", unique: true
    t.index ["workspace_id"], name: "index_ai_agents_on_workspace_id"
  end

  create_table "audit_logs", force: :cascade do |t|
    t.string "action", null: false
    t.bigint "auditable_id"
    t.string "auditable_type"
    t.datetime "created_at", null: false
    t.jsonb "metadata", default: {}, null: false
    t.datetime "occurred_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id"
    t.bigint "workspace_id", null: false
    t.index ["auditable_type", "auditable_id"], name: "index_audit_logs_on_auditable_type_and_auditable_id"
    t.index ["user_id"], name: "index_audit_logs_on_user_id"
    t.index ["workspace_id"], name: "index_audit_logs_on_workspace_id"
  end

  create_table "chatbot_channels", force: :cascade do |t|
    t.bigint "ai_agent_id", null: false
    t.integer "connection_mode", default: 0, null: false, comment: "Connection mode: 0=webhook (production), 1=polling (development)"
    t.datetime "created_at", null: false
    t.string "external_identifier"
    t.string "inbound_channel_name"
    t.datetime "last_delivery_at"
    t.string "last_delivery_status"
    t.datetime "last_inbound_at"
    t.text "last_outbound_error"
    t.datetime "last_poll_at", comment: "Last time polling was performed (for polling mode)"
    t.string "name"
    t.string "outbound_channel_name"
    t.integer "provider", null: false
    t.jsonb "settings", default: {}, null: false
    t.integer "status", default: 0, null: false, comment: "Channel status: 0=draft, 1=active, 2=blocked"
    t.datetime "updated_at", null: false
    t.index ["ai_agent_id", "provider"], name: "index_chatbot_channels_on_ai_agent_id_and_provider", unique: true
    t.index ["ai_agent_id"], name: "index_chatbot_channels_on_ai_agent_id"
  end

  create_table "chatbot_document_chunks", force: :cascade do |t|
    t.bigint "chatbot_document_id", null: false
    t.text "content", null: false
    t.datetime "created_at", null: false
    t.vector "embedding", limit: 1536
    t.integer "embedding_dimension"
    t.string "embedding_model"
    t.integer "position", null: false
    t.integer "token_count", default: 0, null: false
    t.datetime "updated_at", null: false
    t.index ["chatbot_document_id", "position"], name: "idx_document_chunks_on_document_and_position", unique: true
    t.index ["chatbot_document_id"], name: "index_chatbot_document_chunks_on_chatbot_document_id"
  end

  create_table "chatbot_documents", force: :cascade do |t|
    t.bigint "ai_agent_id"
    t.string "content_checksum"
    t.text "content_text", null: false
    t.datetime "created_at", null: false
    t.integer "extraction_status", default: 0, null: false
    t.integer "file_size_bytes", null: false
    t.string "filename", null: false
    t.bigint "knowledge_base_id"
    t.jsonb "metadata", default: {}, null: false
    t.datetime "updated_at", null: false
    t.index ["ai_agent_id"], name: "index_chatbot_documents_on_ai_agent_id"
    t.index ["knowledge_base_id", "content_checksum"], name: "idx_chatbot_documents_on_kb_and_checksum", unique: true, where: "(content_checksum IS NOT NULL)"
    t.index ["knowledge_base_id"], name: "index_chatbot_documents_on_knowledge_base_id"
    t.check_constraint "file_size_bytes <= 5242880", name: "chatbot_documents_max_file_size"
    t.check_constraint "octet_length(content_text) <= 5242880", name: "chatbot_documents_max_content_size"
  end

  create_table "chatbot_versions", force: :cascade do |t|
    t.boolean "active", default: false, null: false
    t.bigint "ai_agent_id", null: false
    t.string "change_reason", null: false
    t.datetime "created_at", null: false
    t.bigint "knowledge_base_revision_id"
    t.jsonb "model_settings", default: {}, null: false
    t.boolean "published", default: false, null: false
    t.text "system_prompt", default: "", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.integer "version_number", null: false
    t.index ["ai_agent_id", "version_number"], name: "index_chatbot_versions_on_ai_agent_id_and_version_number", unique: true
    t.index ["ai_agent_id"], name: "index_chatbot_versions_on_ai_agent_id"
    t.index ["knowledge_base_revision_id"], name: "index_chatbot_versions_on_knowledge_base_revision_id"
    t.index ["user_id"], name: "index_chatbot_versions_on_user_id"
  end

  create_table "conversations", force: :cascade do |t|
    t.bigint "ai_agent_id", null: false
    t.bigint "chatbot_channel_id"
    t.datetime "created_at", null: false
    t.string "external_user_id", null: false
    t.datetime "last_message_at"
    t.datetime "started_at", null: false
    t.datetime "updated_at", null: false
    t.index ["ai_agent_id", "external_user_id"], name: "index_conversations_on_ai_agent_id_and_external_user_id"
    t.index ["ai_agent_id"], name: "index_conversations_on_ai_agent_id"
    t.index ["chatbot_channel_id"], name: "index_conversations_on_chatbot_channel_id"
  end

  create_table "knowledge_base_revisions", force: :cascade do |t|
    t.bigint "ai_agent_id", null: false
    t.datetime "created_at", null: false
    t.jsonb "source_state", default: {}, null: false
    t.integer "status", default: 0, null: false
    t.datetime "updated_at", null: false
    t.integer "version_number", null: false
    t.index ["ai_agent_id", "version_number"], name: "idx_kb_revisions_on_chatbot_version", unique: true
    t.index ["ai_agent_id"], name: "index_knowledge_base_revisions_on_ai_agent_id"
  end

  create_table "knowledge_bases", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.text "description"
    t.string "name", null: false
    t.string "slug", null: false
    t.datetime "updated_at", null: false
    t.bigint "workspace_id", null: false
    t.index ["workspace_id", "slug"], name: "index_knowledge_bases_on_workspace_id_and_slug", unique: true
    t.index ["workspace_id"], name: "index_knowledge_bases_on_workspace_id"
  end

  create_table "messages", force: :cascade do |t|
    t.text "content", default: "", null: false
    t.bigint "conversation_id", null: false
    t.datetime "created_at", null: false
    t.jsonb "metadata", default: {}, null: false
    t.text "redacted_content"
    t.integer "role", null: false
    t.integer "token_count", default: 0, null: false
    t.datetime "updated_at", null: false
    t.index ["conversation_id"], name: "index_messages_on_conversation_id"
  end

  create_table "usage_events", force: :cascade do |t|
    t.bigint "ai_agent_id", null: false
    t.bigint "conversation_id"
    t.datetime "created_at", null: false
    t.integer "embedding_tokens", default: 0, null: false
    t.integer "input_tokens", default: 0, null: false
    t.string "model", null: false
    t.datetime "occurred_at", null: false
    t.integer "output_tokens", default: 0, null: false
    t.string "provider", null: false
    t.string "source_channel", null: false
    t.integer "total_tokens", default: 0, null: false
    t.datetime "updated_at", null: false
    t.index ["ai_agent_id", "occurred_at"], name: "index_usage_events_on_ai_agent_id_and_occurred_at"
    t.index ["ai_agent_id"], name: "index_usage_events_on_ai_agent_id"
    t.index ["conversation_id"], name: "index_usage_events_on_conversation_id"
  end

  create_table "users", force: :cascade do |t|
    t.datetime "confirmation_sent_at"
    t.string "confirmation_token"
    t.datetime "confirmed_at"
    t.datetime "created_at", null: false
    t.string "email", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.string "first_name"
    t.string "last_name"
    t.boolean "platform_admin", default: false, null: false
    t.string "preferred_locale", default: "ru", null: false
    t.datetime "remember_created_at"
    t.datetime "reset_password_sent_at"
    t.string "reset_password_token"
    t.string "unconfirmed_email"
    t.datetime "updated_at", null: false
    t.index ["confirmation_token"], name: "index_users_on_confirmation_token", unique: true
    t.index ["email"], name: "index_users_on_email", unique: true
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
  end

  create_table "workspace_memberships", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.integer "role", default: 0, null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.bigint "workspace_id", null: false
    t.index ["user_id"], name: "index_workspace_memberships_on_user_id"
    t.index ["workspace_id", "user_id"], name: "index_workspace_memberships_on_workspace_id_and_user_id", unique: true
    t.index ["workspace_id"], name: "index_workspace_memberships_on_workspace_id"
  end

  create_table "workspaces", force: :cascade do |t|
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.bigint "owner_id", null: false
    t.string "slug", null: false
    t.datetime "updated_at", null: false
    t.index ["owner_id"], name: "index_workspaces_on_owner_id"
    t.index ["slug"], name: "index_workspaces_on_slug", unique: true
  end

  add_foreign_key "ai_agents", "chatbot_versions", column: "active_version_id"
  add_foreign_key "ai_agents", "chatbot_versions", column: "published_version_id"
  add_foreign_key "ai_agents", "knowledge_bases"
  add_foreign_key "ai_agents", "workspaces"
  add_foreign_key "audit_logs", "users"
  add_foreign_key "audit_logs", "workspaces"
  add_foreign_key "chatbot_channels", "ai_agents"
  add_foreign_key "chatbot_document_chunks", "chatbot_documents"
  add_foreign_key "chatbot_documents", "ai_agents"
  add_foreign_key "chatbot_documents", "knowledge_bases"
  add_foreign_key "chatbot_versions", "ai_agents"
  add_foreign_key "chatbot_versions", "knowledge_base_revisions"
  add_foreign_key "chatbot_versions", "users"
  add_foreign_key "conversations", "ai_agents"
  add_foreign_key "conversations", "chatbot_channels"
  add_foreign_key "knowledge_base_revisions", "ai_agents"
  add_foreign_key "knowledge_bases", "workspaces"
  add_foreign_key "messages", "conversations"
  add_foreign_key "usage_events", "ai_agents"
  add_foreign_key "usage_events", "conversations"
  add_foreign_key "workspace_memberships", "users"
  add_foreign_key "workspace_memberships", "workspaces"
  add_foreign_key "workspaces", "users", column: "owner_id"
end
