class SeedDefaultAiAgentConnectionsAndDropApiKey < ActiveRecord::Migration[8.1]
  class MigrationAiAgentConnection < ApplicationRecord
    self.table_name = "ai_agent_connections"
  end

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

  def up
    PROVIDERS.each do |provider_key, attributes|
      MigrationAiAgentConnection.find_or_create_by!(provider_key: provider_key) do |connection|
        connection.name = attributes[:name]
        connection.default_model = attributes[:default_model]
        connection.settings = {}
        connection.active = true
        connection.blocked = false
        connection.last_test_status = 0
      end
    end

    remove_column :ai_agent_connections, :api_key, :text
  end

  def down
    add_column :ai_agent_connections, :api_key, :text
  end
end
