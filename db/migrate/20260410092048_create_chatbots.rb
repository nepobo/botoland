class CreateChatbots < ActiveRecord::Migration[8.1]
  def change
    create_table :chatbots do |t|
      t.references :workspace, null: false, foreign_key: true
      t.string :name, null: false
      t.string :slug, null: false
      t.text :description
      t.integer :status, null: false, default: 0
      t.string :ai_provider
      t.string :ai_model
      t.integer :logging_mode, null: false, default: 0
      t.bigint :active_version_id
      t.bigint :published_version_id

      t.timestamps
    end

    add_index :chatbots, [ :workspace_id, :slug ], unique: true
    add_index :chatbots, :active_version_id
    add_index :chatbots, :published_version_id
  end
end
