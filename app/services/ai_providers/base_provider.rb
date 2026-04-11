# Base class for AI provider abstraction
# Provides a unified interface for different AI providers
module AiProviders
  class BaseProvider
    class ProviderError < StandardError; end
    class RateLimitError < ProviderError; end
    class AuthenticationError < ProviderError; end
    class InvalidRequestError < ProviderError; end

    attr_reader :model, :api_key

    def initialize(model:, api_key:)
      @model = model
      @api_key = api_key
    end

    # Generate a completion for the given messages
    # @param messages [Array<Hash>] Array of message hashes with :role and :content
    # @param settings [Hash] Model settings (temperature, max_tokens, etc.)
    # @return [Hash] { content:, input_tokens:, output_tokens:, model: }
    def generate(messages:, settings: {})
      raise NotImplementedError, "#{self.class} must implement #generate"
    end

    # Stream a completion for the given messages
    # @param messages [Array<Hash>] Array of message hashes
    # @param settings [Hash] Model settings
    # @yield [String] Each chunk of the response
    # @return [Hash] { content:, input_tokens:, output_tokens:, model: }
    def stream(messages:, settings: {}, &block)
      raise NotImplementedError, "#{self.class} must implement #stream"
    end

    # Count tokens for the given text
    # @param text [String] Text to count
    # @return [Integer] Number of tokens
    def count_tokens(text)
      # Default rough estimation: ~4 characters per token for English
      (text.length / 4.0).ceil
    end

    # Check if this provider supports embeddings
    # @return [Boolean]
    def embeddings_supported?
      false
    end

    # Generate embeddings for the given text
    # @param text [String] Text to embed
    # @return [Hash] { embedding: Array<Float>, model:, dimensions: }
    def generate_embeddings(text)
      raise NotImplementedError, "#{self.class} does not support embeddings"
    end

    # Get provider-specific metadata
    # @return [Hash]
    def metadata
      {
        provider: provider_name,
        model: model,
        embeddings_supported: embeddings_supported?
      }
    end

    protected

    def provider_name
      self.class.name.demodulize.gsub("Provider", "").downcase
    end

    def format_messages_for_api(messages)
      messages.map do |msg|
        {
          role: msg[:role].to_s,
          content: msg[:content]
        }
      end
    end

    def slice_supported_settings(settings, *allowed_keys)
      settings.to_h.symbolize_keys.slice(*allowed_keys).reject { |_key, value| value.nil? }
    end

    def handle_api_error(error)
      case error
      when Net::HTTPUnauthorized, Net::HTTPForbidden
        raise AuthenticationError, "Authentication failed: #{error.message}"
      when Net::HTTPTooManyRequests
        raise RateLimitError, "Rate limit exceeded: #{error.message}"
      when Net::HTTPBadRequest
        raise InvalidRequestError, "Invalid request: #{error.message}"
      else
        raise ProviderError, "API error: #{error.message}"
      end
    end
  end
end
