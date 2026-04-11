class ChatbotPolicy < ApplicationPolicy
  delegate :show?, to: :workspace_policy

  def create?
    workspace_policy.update?
  end

  delegate :update?, to: :workspace_policy

  delegate :destroy?, to: :workspace_policy

  # Document management permissions
  def manage_documents?
    workspace_policy.update?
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
