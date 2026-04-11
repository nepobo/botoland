class WorkspaceMembersController < ApplicationController
  before_action :authenticate_user!
  before_action :set_workspace
  before_action :authorize_workspace_management
  before_action :set_membership, only: %i[update destroy]

  def index
    @memberships = @workspace.workspace_memberships.includes(:user).order(created_at: :desc)
    @pending_invitation = WorkspaceMembership.new
  end

  def create
    # Find or create user by email
    user = User.find_by(email: membership_params[:email])

    unless user
      redirect_to workspace_members_path(@workspace),
                  alert: "User with email #{membership_params[:email]} not found. They must register first."
      return
    end

    # Check if user is already a member
    if @workspace.workspace_memberships.exists?(user: user)
      redirect_to workspace_members_path(@workspace),
                  alert: "#{user.email} is already a member of this workspace."
      return
    end

    membership = @workspace.workspace_memberships.build(
      user: user,
      role: membership_params[:role] || "operator"
    )

    if membership.save
      # TODO: Send invitation email
      redirect_to workspace_members_path(@workspace),
                  notice: "#{user.email} has been added to the workspace as #{membership.role}."
    else
      @memberships = @workspace.workspace_memberships.includes(:user).order(created_at: :desc)
      @pending_invitation = membership
      render :index, status: :unprocessable_content
    end
  end

  def update
    # Prevent changing owner role
    if @membership.owner?
      redirect_to workspace_members_path(@workspace),
                  alert: "Cannot change the owner's role."
      return
    end

    # Prevent removing last admin
    if @membership.workspace_admin? &&
       params[:workspace_membership][:role] == "operator" &&
       @workspace.workspace_memberships.workspace_admin.one?
      redirect_to workspace_members_path(@workspace),
                  alert: "Cannot remove the last workspace admin."
      return
    end

    if @membership.update(role: params[:workspace_membership][:role])
      redirect_to workspace_members_path(@workspace),
                  notice: "Member role updated successfully."
    else
      redirect_to workspace_members_path(@workspace),
                  alert: "Failed to update member role."
    end
  end

  def destroy
    # Prevent removing owner
    if @membership.owner?
      redirect_to workspace_members_path(@workspace),
                  alert: "Cannot remove the workspace owner."
      return
    end

    # Prevent removing last admin
    if @membership.workspace_admin? && @workspace.workspace_memberships.workspace_admin.one?
      redirect_to workspace_members_path(@workspace),
                  alert: "Cannot remove the last workspace admin."
      return
    end

    @membership.destroy
    redirect_to workspace_members_path(@workspace),
                notice: "Member removed from workspace."
  end

  private

  def set_workspace
    @workspace = Workspace.find(params[:workspace_id])
  end

  def set_membership
    @membership = @workspace.workspace_memberships.find(params[:id])
  end

  def authorize_workspace_management
    authorize @workspace, :update?
  end

  def membership_params
    params.expect(workspace_membership: %i[email role])
  end
end
