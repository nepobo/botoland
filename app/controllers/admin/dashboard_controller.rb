module Admin
  class DashboardController < ApplicationController
    before_action :authenticate_user!
    before_action :require_platform_admin!

    def index
      @users_count = User.count
      @workspaces_count = Workspace.count
      @ai_agents_count = AiAgent.count
      @ai_agent_connections_count = AiAgentConnection.count
      @audit_logs = AuditLog.order(occurred_at: :desc).limit(20)
    end
  end
end
