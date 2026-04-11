module AiProviders
  class ConnectionRegistry
    class ConnectionError < StandardError; end
    class ProviderBlockedError < ConnectionError; end

    class << self
      def resolve(provider:, model: nil, **options)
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

        if api_key.blank?
          raise ConnectionError, "API credentials are not configured for #{ProviderFactory.display_name(provider_key)}"
        end

        ProviderFactory.create(
          provider: provider_key,
          model: resolved_model,
          api_key: api_key,
          **merged_options
        )
      end
    end
  end
end
