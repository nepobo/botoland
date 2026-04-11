module Admin
  class UsersController < ApplicationController
    before_action :authenticate_user!
    before_action :require_platform_admin!
    before_action :set_user, only: %i[show edit update toggle_platform_admin toggle_active]

    def index
      @users = User.order(created_at: :desc).page(params[:page]).per(25)
      @stats = {
        total: User.count,
        platform_admins: User.where(platform_admin: true).count,
        confirmed: User.where.not(confirmed_at: nil).count,
        recent: User.where(created_at: 7.days.ago..).count
      }
    end

    def show
      @workspaces = @user.workspaces.includes(:owner)
      @owned_workspaces = @user.owned_workspaces
      @memberships = @user.workspace_memberships.includes(:workspace)
    end

    def edit; end

    def update
      if @user.update(user_params)
        redirect_to admin_user_path(@user), notice: "User updated successfully."
      else
        render :edit, status: :unprocessable_content
      end
    end

    def toggle_platform_admin
      if @user == current_user
        redirect_to admin_user_path(@user), alert: "You cannot change your own admin status."
        return
      end

      @user.update!(platform_admin: !@user.platform_admin)
      status = @user.platform_admin? ? "granted" : "revoked"

      redirect_to admin_user_path(@user), notice: "Platform admin access #{status} for #{@user.email}."
    end

    def toggle_active
      if @user == current_user
        redirect_to admin_user_path(@user), alert: "You cannot deactivate your own account."
        return
      end

      # Toggle confirmed_at to simulate active/inactive
      if @user.confirmed_at
        @user.update!(confirmed_at: nil)
        status = "deactivated"
      else
        @user.update!(confirmed_at: Time.current)
        status = "activated"
      end

      redirect_to admin_user_path(@user), notice: "User #{status} successfully."
    end

    private

    def set_user
      @user = User.find(params[:id])
    end

    def user_params
      params.expect(user: %i[first_name last_name email])
    end
  end
end
