class ApplicationController < ActionController::Base
  include Pundit::Authorization

  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  rescue_from Pundit::NotAuthorizedError, with: :handle_not_authorized

  private

  def require_platform_admin!
    return if current_user&.platform_admin?

    redirect_to authenticated_root_path, alert: "You are not allowed to access this area."
  end

  def handle_not_authorized
    redirect_to authenticated_root_path, alert: "You are not allowed to perform this action."
  end
end
