class WorkspacePolicy < ApplicationPolicy
  def index?
    user.present?
  end

  def show?
    user.platform_admin? || membership.present?
  end

  def create?
    user.present?
  end

  def update?
    user.platform_admin? || membership&.owner? || membership&.admin?
  end

  def destroy?
    user.platform_admin? || membership&.owner?
  end

  class Scope < Scope
    def resolve
      return scope.all if user&.platform_admin?
      return scope.none unless user

      scope.joins(:workspace_memberships).where(workspace_memberships: { user_id: user.id }).distinct
    end
  end

  private

  def membership
    @membership ||= user&.membership_for(record)
  end
end
