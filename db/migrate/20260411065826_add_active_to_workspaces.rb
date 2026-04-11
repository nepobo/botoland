class AddActiveToWorkspaces < ActiveRecord::Migration[8.1]
  def change
    add_column :workspaces, :active, :boolean, default: true, null: false
  end
end
