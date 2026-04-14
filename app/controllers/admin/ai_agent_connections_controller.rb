module Admin
  class AiAgentConnectionsController < ApplicationController
    before_action :authenticate_user!
    before_action :require_platform_admin!
    before_action :set_connection, only: %i[edit update test_connection toggle_block]

    def index
      @connections = AiAgentConnection.order(:provider_key).to_a.sort_by do |connection|
        [status_sort_priority(connection), connection.provider_key.to_s]
      end
      @provider_options = AiAgentConnection.available_new_provider_options
      @unavailable_connections = @connections.reject(&:credentials_configured?)

      # Debug info: current credentials
      @credentials_debug = AiProviders::ProviderFactory.supported_providers.map do |provider|
        creds = AiProviders::ProviderFactory.credentials(provider)
        {
          provider: provider,
          namespace: AiProviders::ProviderFactory.credential_namespace(provider),
          keys: creds.transform_values { |v| mask_credential(v) }
        }
      end
    end

    def new
      @connection = AiAgentConnection.new(active: true)
      @provider_options = AiAgentConnection.available_new_provider_options
    end

    def edit
      @provider_options = [[@connection.provider_label, @connection.provider_key]]
    end

    def create
      @connection = AiAgentConnection.new(connection_params)
      @provider_options = AiAgentConnection.available_new_provider_options

      return render_invalid_settings(:new) if @invalid_settings_json

      if @connection.save
        redirect_to admin_ai_agent_connections_path, notice: t("admin.ai_providers.create_success")
      else
        render :new, status: :unprocessable_content
      end
    end

    def update
      @provider_options = [[@connection.provider_label, @connection.provider_key]]

      @connection.assign_attributes(connection_params)
      return render_invalid_settings(:edit) if @invalid_settings_json

      if @connection.save
        redirect_to admin_ai_agent_connections_path, notice: t("admin.ai_providers.update_success")
      else
        render :edit, status: :unprocessable_content
      end
    end

    def test_connection
      result = AiProviders::ConnectionTester.new(@connection).call

      if result[:ok]
        redirect_to admin_ai_agent_connections_path,
                    notice: t("admin.ai_providers.test_success", message: result[:message])
      else
        redirect_to admin_ai_agent_connections_path, alert: t("admin.ai_providers.test_failed", error: result[:message])
      end
    end

    def toggle_block
      @connection.update!(blocked: !@connection.blocked?)

      notice_key = @connection.blocked? ? "admin.ai_providers.blocked" : "admin.ai_providers.unblocked"
      redirect_to admin_ai_agent_connections_path, notice: t(notice_key, name: @connection.name)
    end

    private

    def set_connection
      @connection = AiAgentConnection.find(params[:id])
    end

    def connection_params
      permitted = params.expect(ai_agent_connection: %i[provider_key name default_model active blocked settings_json])
      settings_json = permitted.delete(:settings_json)
      permitted[:settings] = parse_settings_json(settings_json)
      permitted.except(:blocked)
    end

    def parse_settings_json(value)
      return {} if value.blank?

      JSON.parse(value)
    rescue JSON::ParserError
      @invalid_settings_json = true
      {}
    end

    def render_invalid_settings(template)
      @connection.errors.add(:settings, t("admin.ai_providers.invalid_settings_json"))
      render template, status: :unprocessable_content
    end

    def mask_credential(value)
      return nil if value.blank?

      value_str = value.to_s
      return value_str if value_str.length < 10

      "#{value_str[0..5]}...#{value_str[-4..-1]} (length: #{value_str.length})"
    end

    def status_sort_priority(connection)
      return 0 if connection.active? && !connection.blocked? && connection.credentials_configured?
      return 1 if !connection.blocked? && connection.credentials_configured?
      return 2 if connection.blocked?

      3
    end
  end
end
