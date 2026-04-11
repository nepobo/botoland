class UpdateWorkspaceMembershipRoles < ActiveRecord::Migration[8.1]
  def up
    # Update existing role values to match new enum names
    # member (0) -> operator (0) - no change needed
    # admin (1) -> workspace_admin (1) - no change needed
    # owner (2) -> owner (2) - no change needed
    # The integer values remain the same, only the enum names changed
    # So no data migration is actually needed - the model change handles it
  end

  def down
    # Reversible - the integer values are the same
  end
end
