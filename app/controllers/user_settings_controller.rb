class UserSettingsController < ApplicationController
  before_action :authenticate_user!

  def edit
    @user = current_user
  end

  def update
    @user = current_user

    if @user.update(user_settings_params)
      redirect_to edit_settings_path, notice: t("user_settings.updated")
    else
      render :edit, status: :unprocessable_content
    end
  end

  private

  def user_settings_params
    params.expect(user: [:preferred_locale])
  end
end
