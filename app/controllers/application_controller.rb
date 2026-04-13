class ApplicationController < ActionController::Base
  include Pundit::Authorization

  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes
  before_action :set_locale

  rescue_from Pundit::NotAuthorizedError, with: :handle_not_authorized

  private

  def require_platform_admin!
    return if current_user&.platform_admin?

    redirect_to authenticated_root_path, alert: t("errors.not_allowed")
  end

  def handle_not_authorized
    redirect_to authenticated_root_path, alert: t("errors.not_allowed_action")
  end

  def set_locale
    I18n.locale = resolve_locale
  end

  def resolve_locale
    locale = current_user&.preferred_locale.presence || I18n.default_locale
    locale = locale.to_sym if locale.respond_to?(:to_sym)

    I18n.available_locales.include?(locale) ? locale : I18n.default_locale
  end
end
