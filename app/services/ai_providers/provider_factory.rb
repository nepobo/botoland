# Factory for creating AI provider instances
module AiProviders
  class ProviderFactory
    OPENAI_MODEL_ALIASES = {
      "gpt-4-mini" => "gpt-4o-mini"
    }.freeze

    POPULAR_MODELS = {
      "openai" => [
        "gpt-4o",
        "gpt-4o-mini",
        "gpt-4-turbo",
        "gpt-3.5-turbo"
      ],
      "gemini" => [
        "gemini-1.5-pro",
        "gemini-1.5-flash",
        "gemini-pro"
      ],
      "yandex_gpt" => %w[
        yandexgpt-pro
        yandexgpt
        yandexgpt-lite
      ],
      "deepseek" => %w[
        deepseek-chat
        deepseek-reasoner
      ]
    }.freeze

    PROVIDERS = {
      "openai" => {
        class_name: "AiProviders::OpenaiProvider",
        display_name: "OpenAI",
        default_model: "gpt-4o-mini",
        supported_models: nil,
        embeddings_supported: true,
        default_options: {},
        credential_namespace: :openai,
        required_credentials: %i[api_key],
        credential_example: {
          api_key: "your_openai_api_key"
        }
      },
      "gemini" => {
        class_name: "AiProviders::GeminiProvider",
        display_name: "Google Gemini",
        default_model: "gemini-1.5-flash",
        supported_models: nil,
        embeddings_supported: true,
        default_options: {},
        credential_namespace: :gemini,
        required_credentials: %i[api_key],
        credential_example: {
          api_key: "your_gemini_api_key"
        }
      },
      "yandex_gpt" => {
        class_name: "AiProviders::YandexGptProvider",
        display_name: "Yandex GPT",
        default_model: "yandexgpt-lite",
        supported_models: nil,
        embeddings_supported: true,
        default_options: {},
        credential_namespace: :yandex_gpt,
        required_credentials: %i[api_key folder_id],
        credential_example: {
          api_key: "your_yandex_gpt_api_key",
          folder_id: "your_yandex_folder_id"
        }
      },
      "deepseek" => {
        class_name: "AiProviders::DeepseekProvider",
        display_name: "DeepSeek",
        default_model: "deepseek-chat",
        supported_models: %w[deepseek-chat deepseek-reasoner],
        embeddings_supported: false,
        default_options: {},
        credential_namespace: :deepseek,
        required_credentials: %i[api_key],
        credential_example: {
          api_key: "your_deepseek_api_key"
        }
      }
    }.freeze

    class << self
      # Create a provider instance
      # @param provider [String] Provider name (openai, gemini, yandex_gpt, deepseek)
      # @param api_key [String] API key for the provider (optional, reads from ENV/credentials)
      # @param options [Hash] Additional provider-specific options
      # @return [BaseProvider]
      def create(provider:, model: nil, api_key: nil, **options)
        provider_config = PROVIDERS[provider.to_s.downcase]
        provider_class_name = provider_config&.fetch(:class_name, nil)

        unless provider_class_name
          raise ArgumentError, "Unknown provider: #{provider}. Available: #{PROVIDERS.keys.join(', ')}"
        end

        provider_class = provider_class_name.constantize

        # Build initialization arguments based on provider
        init_args = { model: model || provider_config[:default_model], api_key: api_key }.compact

        # Add provider-specific options
        case provider.to_s.downcase
        when "yandex_gpt"
          init_args[:folder_id] = options[:folder_id] if options[:folder_id]
        end

        provider_class.new(**init_args)
      rescue NameError
        raise ArgumentError, "Provider class not found: #{provider_class_name}"
      end

      # Get list of supported providers
      # @return [Array<String>]
      def supported_providers
        PROVIDERS.keys
      end

      def provider_options
        PROVIDERS.map { |key, value| [value[:display_name], key] }
      end

      def available_provider_options
        PROVIDERS.each_with_object([]) do |(key, value), options|
          options << [value[:display_name], key] if credentials_configured?(key)
        end
      end

      def display_name(provider)
        PROVIDERS.fetch(provider.to_s.downcase, {}).fetch(:display_name, provider.to_s.humanize)
      end

      def default_model(provider)
        PROVIDERS.fetch(provider.to_s.downcase, {}).fetch(:default_model, nil)
      end

      def default_options(provider)
        PROVIDERS.fetch(provider.to_s.downcase, {}).fetch(:default_options, {})
      end

      def supported_models(provider)
        provider_config(provider).fetch(:supported_models, nil)
      end

      def popular_models(provider)
        POPULAR_MODELS.fetch(provider.to_s.downcase, [])
      end

      def model_supported?(provider, model)
        allowed_models = supported_models(provider)
        return true if allowed_models.blank?

        allowed_models.include?(model.to_s)
      end

      def normalize_model(provider, model)
        candidate_model = normalize_model_alias(provider, model.presence || default_model(provider))
        return candidate_model if model_supported?(provider, candidate_model)

        default_model(provider)
      end

      def credential_namespace(provider)
        provider_config(provider).fetch(:credential_namespace, nil)
      end

      def required_credentials(provider)
        provider_config(provider).fetch(:required_credentials, [])
      end

      def credentials(provider)
        namespace = credential_namespace(provider)
        return {} if namespace.blank?

        required_credentials(provider).index_with do |key|
          Rails.application.credentials.dig(namespace, key)
        end
      end

      def missing_credential_keys(provider)
        credentials(provider).select { |_key, value| value.blank? }.keys
      end

      def credentials_configured?(provider)
        supported?(provider) && missing_credential_keys(provider).empty?
      end

      def credential_example(provider)
        provider_config(provider).fetch(:credential_example, {})
      end

      def credential_example_yaml(provider)
        namespace = credential_namespace(provider)
        example = credential_example(provider)
        return [] if namespace.blank? || example.empty?

        ["#{namespace}:", *example.map { |key, value| "  #{key}: #{value}" }]
      end

      def build_credential_options(provider)
        case provider.to_s.downcase
        when "yandex_gpt"
          { folder_id: credentials(provider)[:folder_id] }.compact
        else
          {}
        end
      end

      # Check if provider is supported
      # @param provider [String]
      # @return [Boolean]
      def supported?(provider)
        PROVIDERS.key?(provider.to_s.downcase)
      end

      # Check if a provider supports embedding generation (without instantiating it)
      # @param provider [String]
      # @return [Boolean]
      def embeddings_supported?(provider)
        PROVIDERS.dig(provider.to_s.downcase, :embeddings_supported) || false
      end

      private

      def normalize_model_alias(provider, model)
        return model if model.blank?

        case provider.to_s.downcase
        when "openai"
          OPENAI_MODEL_ALIASES.fetch(model, model)
        else
          model
        end
      end

      def provider_config(provider)
        PROVIDERS.fetch(provider.to_s.downcase, {})
      end
    end
  end
end
