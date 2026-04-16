class CreateChatbotChannels < ActiveRecord::Migration[8.1]
  def change
    create_table :chatbot_channels do |t|
      t.references :ai_agent, null: false, foreign_key: true
      t.integer :provider, null: false
      t.string :name
      t.string :external_identifier
      t.string :outbound_channel_name
      t.string :inbound_channel_name
      t.integer :status, null: false, default: 0, comment: "Channel status: 0=draft, 1=active, 2=blocked"
      t.integer :connection_mode, default: 0, null: false, comment: "Connection mode: 0=webhook (production), 1=polling (development)"
      t.jsonb :settings, null: false, default: {}
      t.string :last_delivery_status
      t.datetime :last_delivery_at
      t.datetime :last_inbound_at
      t.datetime :last_poll_at, comment: "Last time polling was performed (for polling mode)"
      t.text :last_outbound_error

      t.timestamps
    end

    add_index :chatbot_channels, [ :ai_agent_id, :provider ], unique: true
  end
end
