class CreateMessages < ActiveRecord::Migration[8.1]
  def change
    create_table :messages do |t|
      t.references :conversation, null: false, foreign_key: true
      t.integer :role, null: false
      t.text :content, null: false, default: ""
      t.text :redacted_content
      t.integer :token_count, null: false, default: 0
      t.jsonb :metadata, null: false, default: {}

      t.timestamps
    end
  end
end
