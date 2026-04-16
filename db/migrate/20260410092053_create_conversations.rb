class CreateConversations < ActiveRecord::Migration[8.1]
  def change
    create_table :conversations do |t|
      t.references :ai_agent, null: false, foreign_key: true
      t.references :chatbot_channel, foreign_key: true
      t.string :external_user_id, null: false
      t.datetime :started_at, null: false
      t.datetime :last_message_at

      t.timestamps
    end

    add_index :conversations, [ :ai_agent_id, :external_user_id ]
  end
end
