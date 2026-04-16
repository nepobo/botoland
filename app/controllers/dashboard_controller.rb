class DashboardController < ApplicationController
  before_action :authenticate_user!

  def index
    @workspaces = policy_scope(Workspace).includes(:ai_agents)
    @recent_audit_logs = AuditLog.where(workspace: @workspaces).order(occurred_at: :desc).limit(10)
  end
end
