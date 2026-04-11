# OpenAI provider implementation
require "net/http"
require "json"

module AiProviders
  class OpenaiProvider < BaseProvider
    API_BASE_URL = "https://api.openai.com/v1".freeze
    API_VERSION = "v1".freeze # OpenAI API version (in URL path)
    EMBEDDING_MODEL = "text-embedding-3-small".freeze
    EMBEDDING_DIMENSIONS = 1536

    def generate(messages:, settings: {})
      response = call_api(
        endpoint: "/chat/completions",
        body: build_request_body(messages, settings, stream: false)
      )

      parse_completion_response(response)
    end

    def stream(messages:, settings: {}, &block)
      full_content = ""
      input_tokens = 0
      output_tokens = 0

      call_streaming_api(
        endpoint: "/chat/completions",
        body: build_request_body(messages, settings, stream: true)
      ) do |chunk|
        next if chunk.strip.empty?
        next if chunk == "data: [DONE]"

        data = JSON.parse(chunk.sub(/^data: /, ""))
        delta = data.dig("choices", 0, "delta", "content")

        if delta
          full_content << delta
          yield delta if block_given?
        end

        # Token counts are in the final message
        if data["usage"]
          input_tokens = data.dig("usage", "prompt_tokens") || 0
          output_tokens = data.dig("usage", "completion_tokens") || 0
        end
      rescue JSON::ParserError
        # Skip invalid chunks
      end

      # Estimate tokens if not provided
      input_tokens = count_tokens(messages.pluck(:content).join) if input_tokens.zero?
      output_tokens = count_tokens(full_content) if output_tokens.zero?

      {
        content: full_content,
        input_tokens: input_tokens,
        output_tokens: output_tokens,
        model: model
      }
    end

    def embeddings_supported?
      true
    end

    def generate_embeddings(text)
      response = call_api(
        endpoint: "/embeddings",
        body: {
          input: text,
          model: EMBEDDING_MODEL,
          dimensions: EMBEDDING_DIMENSIONS
        }
      )

      {
        embedding: response.dig("data", 0, "embedding"),
        model: EMBEDDING_MODEL,
        dimensions: EMBEDDING_DIMENSIONS
      }
    end

    def count_tokens(text)
      # OpenAI's tiktoken would be ideal, but for now use estimation
      # GPT models average ~4 chars per token
      (text.length / 4.0).ceil
    end

    def metadata
      super.merge(
        api_version: API_VERSION,
        api_base_url: API_BASE_URL,
        embedding_model: EMBEDDING_MODEL
      )
    end

    private

    def build_request_body(messages, settings, stream:)
      {
        model: model,
        messages: format_messages_for_api(messages),
        stream: stream
      }.merge(
        {
          temperature: 0.7,
          max_tokens: 1000
        }.merge(
          slice_supported_settings(
            settings,
            :temperature,
            :max_tokens,
            :top_p,
            :presence_penalty,
            :frequency_penalty,
            :stop,
            :response_format,
            :tools,
            :tool_choice,
            :logprobs,
            :top_logprobs
          )
        )
      )
    end

    def call_api(endpoint:, body:)
      uri = URI("#{API_BASE_URL}#{endpoint}")
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = true
      http.read_timeout = 30

      request = Net::HTTP::Post.new(uri.path)
      request["Authorization"] = "Bearer #{api_key}"
      request["Content-Type"] = "application/json"
      request.body = body.to_json

      response = http.request(request)

      handle_api_error(response) unless response.is_a?(Net::HTTPSuccess)

      JSON.parse(response.body)
    rescue StandardError => e
      raise ProviderError, "OpenAI API call failed: #{e.message}"
    end

    def call_streaming_api(endpoint:, body:, &block)
      uri = URI("#{API_BASE_URL}#{endpoint}")
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = true
      http.read_timeout = 60

      request = Net::HTTP::Post.new(uri.path)
      request["Authorization"] = "Bearer #{api_key}"
      request["Content-Type"] = "application/json"
      request.body = body.to_json

      http.request(request) do |response|
        handle_api_error(response) unless response.is_a?(Net::HTTPSuccess)

        response.read_body do |chunk|
          chunk.each_line do |line|
            yield line if block_given?
          end
        end
      end
    rescue StandardError => e
      raise ProviderError, "OpenAI streaming failed: #{e.message}"
    end

    def parse_completion_response(response)
      {
        content: response.dig("choices", 0, "message", "content"),
        input_tokens: response.dig("usage", "prompt_tokens") || 0,
        output_tokens: response.dig("usage", "completion_tokens") || 0,
        model: response["model"] || model
      }
    end
  end
end
