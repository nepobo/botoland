class CreateAiAgentConnections < ActiveRecord::Migration[8.1]
  PROVIDERS = {
    "openai" => {
      name: "OpenAI",
      default_model: "gpt-4o-mini"
    },
    "gemini" => {
      name: "Google Gemini",
      default_model: "gemini-1.5-flash"
    },
    "yandex_gpt" => {
      name: "Yandex GPT",
      default_model: "yandexgpt-lite"
    },
    "deepseek" => {
      name: "DeepSeek",
      default_model: "deepseek-chat"
    }
  }.freeze

  class MigrationAiAgentConnection < ApplicationRecord
    self.table_name = "ai_agent_connections"
  end

  def up
    create_table :ai_agent_connections do |t|
      t.string :provider_key, null: false
      t.string :name, null: false
      t.string :default_model
      t.jsonb :settings, null: false, default: {}
      t.boolean :active, null: false, default: true
      t.boolean :blocked, null: false, default: false
      t.integer :last_test_status, null: false, default: 0
      t.datetime :last_tested_at
      t.text :last_test_error

      t.timestamps
    end

    add_index :ai_agent_connections, :provider_key, unique: true

    MigrationAiAgentConnection.reset_column_information

    PROVIDERS.each do |provider_key, attributes|
      MigrationAiAgentConnection.create!(
        provider_key: provider_key,
        name: attributes[:name],
        default_model: attributes[:default_model],
        settings: {},
        active: true,
        blocked: false,
        last_test_status: 0
      )
    end
  end

  def down
    drop_table :ai_agent_connections
  end
end
