class CreateChatbotChannels < ActiveRecord::Migration[8.1]
  def change
    create_table :chatbot_channels do |t|
      t.references :chatbot, null: false, foreign_key: true
      t.integer :provider, null: false
      t.string :external_identifier
      t.integer :status, null: false, default: 0
      t.jsonb :settings, null: false, default: {}
      t.string :last_delivery_status
      t.datetime :last_inbound_at
      t.text :last_outbound_error

      t.timestamps
    end

    add_index :chatbot_channels, [ :chatbot_id, :provider ], unique: true
  end
end
