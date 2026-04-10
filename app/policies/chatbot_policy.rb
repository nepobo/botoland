class ChatbotPolicy < ApplicationPolicy
  def show?
    workspace_policy.show?
  end

  def create?
    workspace_policy.update?
  end

  def update?
    workspace_policy.update?
  end

  def destroy?
    workspace_policy.destroy?
  end

  class Scope < Scope
    def resolve
      return scope.all if user&.platform_admin?
      return scope.none unless user

      scope.joins(workspace: :workspace_memberships).where(workspace_memberships: { user_id: user.id }).distinct
    end
  end

  private

  def workspace_policy
    @workspace_policy ||= WorkspacePolicy.new(user, record.workspace)
  end
end
