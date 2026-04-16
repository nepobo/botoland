module AiProviders
  class ConnectionRegistry
    class ConnectionError < StandardError; end
    class ProviderBlockedError < ConnectionError; end

    class << self
      def resolve(provider:, model: nil, ai_agent: nil, **options)
        provider_key = provider.to_s.downcase
        connection = AiAgentConnection.find_by(provider_key: provider_key)

        if connection&.blocked?
          raise ProviderBlockedError,
                "Provider #{ProviderFactory.display_name(provider_key)} is blocked by an administrator"
        end

        credential_values = ProviderFactory.credentials(provider_key)
        api_key = credential_values[:api_key]
        merged_options = ProviderFactory.default_options(provider_key)
                                        .merge(ProviderFactory.build_credential_options(provider_key))
                                        .merge(connection&.connection_options || {})
                                        .merge(options.compact)
        requested_model = model.presence || connection&.default_model.presence || ProviderFactory.default_model(provider_key)
        resolved_model = ProviderFactory.normalize_model(provider_key, requested_model)

        Rails.logger.info(
          "[AI_DEBUG][ConnectionRegistry] resolving #{format_ai_agent_label(ai_agent)} " \
          "provider=#{provider_key} requested_model=#{requested_model.inspect} " \
          "resolved_model=#{resolved_model.inspect} connection_id=#{connection&.id.inspect} " \
          "active=#{connection&.active?} blocked=#{connection&.blocked?} " \
          "option_keys=#{merged_options.keys.map(&:to_s).sort.join(',')}"
        )

        if api_key.blank?
          raise ConnectionError, "API credentials are not configured for #{ProviderFactory.display_name(provider_key)}"
        end

        provider_instance = ProviderFactory.create(
          provider: provider_key,
          model: resolved_model,
          api_key: api_key,
          **merged_options
        )

        Rails.logger.info(
          "[AI_DEBUG][ConnectionRegistry] resolved #{format_ai_agent_label(ai_agent)} " \
          "provider=#{provider_key} class=#{provider_instance.class.name} model=#{resolved_model.inspect}"
        )

        provider_instance
      rescue StandardError => e
        Rails.logger.error(
          "[AI_DEBUG][ConnectionRegistry] failed #{format_ai_agent_label(ai_agent)} " \
          "provider=#{provider_key} requested_model=#{model.inspect} error=#{e.class}: #{e.message}"
        )
        raise
      end

      private

      def format_ai_agent_label(ai_agent)
        return "ai_agent_id=nil ai_agent_name=nil" if ai_agent.blank?

        "ai_agent_id=#{ai_agent.id.inspect} ai_agent_name=#{ai_agent.name.inspect}"
      end
    end
  end
end
