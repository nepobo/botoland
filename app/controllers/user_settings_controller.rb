class UserSettingsController < ApplicationController
  before_action :authenticate_user!

  def edit
    @user = current_user
  end

  def update
    @user = current_user
    attributes = user_settings_params

    updated =
      if password_change_requested?(attributes)
        @user.update_with_password(attributes).tap do |result|
          bypass_sign_in(@user) if result
        end
      else
        attributes.delete(:current_password)
        attributes.delete(:password)
        attributes.delete(:password_confirmation)
        @user.update(attributes)
      end

    if updated
      redirect_to edit_settings_path, notice: t("user_settings.updated")
    else
      render :edit, status: :unprocessable_content
    end
  end

  private

  def user_settings_params
    params.expect(user: %i[first_name last_name preferred_locale current_password password password_confirmation])
  end

  def password_change_requested?(attributes)
    attributes[:current_password].present? || attributes[:password].present? || attributes[:password_confirmation].present?
  end
end
