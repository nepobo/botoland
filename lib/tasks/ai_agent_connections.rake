namespace :ai_agent_connections do
  desc "Sync supported AI provider connections into the database"
  task sync: :environment do
    AiAgentConnection.sync_supported!

    puts "Synced AI agent connections:"
    AiAgentConnection.order(:provider_key).find_each do |connection|
      status = if connection.credentials_configured?
                 "credentials configured"
               else
                 "missing credentials: #{connection.missing_credential_keys.join(', ')}"
               end

      puts "- #{connection.provider_key}: #{status}"
    end
  end
end
