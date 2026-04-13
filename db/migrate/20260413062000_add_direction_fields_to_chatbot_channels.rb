class AddDirectionFieldsToChatbotChannels < ActiveRecord::Migration[8.1]
  def change
    add_column :chatbot_channels, :outbound_channel_name, :string
    add_column :chatbot_channels, :inbound_channel_name, :string
  end
end
