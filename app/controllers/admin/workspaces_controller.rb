module Admin
  class WorkspacesController < ApplicationController
    before_action :authenticate_user!
    before_action :require_platform_admin!
    before_action :set_workspace, only: %i[show edit update toggle_active]

    def index
      @workspaces = Workspace.includes(:owner, :ai_agents, :workspace_memberships)
                             .order(created_at: :desc)
                             .page(params[:page])
                             .per(25)

      @stats = {
        total: Workspace.count,
        active: Workspace.where(active: true).count,
        with_bots: Workspace.joins(:ai_agents).distinct.count,
        recent: Workspace.where("created_at > ?", 7.days.ago).count
      }
    end

    def show
      @ai_agents = @workspace.ai_agents.order(created_at: :desc)
      @members = @workspace.workspace_memberships.includes(:user).order(created_at: :asc)
      @stats = @workspace.ai_agents.group(:status).count
      @recent_activity = AuditLog.where(workspace_id: @workspace.id)
                                 .order(occurred_at: :desc)
                                 .limit(20)
    end

    def edit; end

    def update
      if @workspace.update(workspace_params)
        redirect_to admin_workspace_path(@workspace), notice: "Workspace updated successfully."
      else
        render :edit, status: :unprocessable_content
      end
    end

    def toggle_active
      new_status = !@workspace.active
      @workspace.update!(active: new_status)

      action = new_status ? "activated" : "deactivated"
      AuditLog.create!(
        action: "admin_workspace_#{action}",
        actor_type: "User",
        actor_id: current_user.id,
        workspace_id: @workspace.id,
        metadata: { admin_id: current_user.id }
      )

      redirect_to admin_workspaces_path, notice: "Workspace #{action} successfully."
    end

    private

    def set_workspace
      @workspace = Workspace.find(params[:id])
    end

    def workspace_params
      params.expect(workspace: %i[name slug active])
    end
  end
end
