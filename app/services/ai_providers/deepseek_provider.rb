# frozen_string_literal: true

require "net/http"
require "json"

module AiProviders
  # DeepSeek AI provider implementation
  # Uses DeepSeek's official chat completions API
  # API Docs: https://api-docs.deepseek.com/
  class DeepseekProvider < BaseProvider
    API_URL = "https://api.deepseek.com"

    def initialize(model:, api_key:, **)
      super(model: model.presence || "deepseek-chat", api_key: api_key)
      raise ArgumentError, "DeepSeek API key is required" if @api_key.blank?
    end

    def generate(messages:, settings: {})
      request_model = settings[:model] || model
      request_body = build_request_body(messages, settings, request_model, stream: false).to_json

      response = call_api("chat/completions", request_body)
      parse_completion_response(response)
    rescue StandardError => e
      raise ProviderError, "DeepSeek API call failed: #{e.message}"
    end

    def stream(messages:, settings: {}, &block)
      request_model = settings[:model] || model
      request_body = build_request_body(messages, settings, request_model, stream: true).to_json

      full_content = ""
      total_tokens = 0

      call_streaming_api("chat/completions", request_body) do |chunk|
        if chunk.dig("choices", 0, "delta", "content")
          content_chunk = chunk["choices"][0]["delta"]["content"]
          full_content += content_chunk
          yield content_chunk if block_given?
        end

        total_tokens = chunk["usage"]["total_tokens"] || 0 if chunk["usage"]
      end

      {
        content: full_content,
        input_tokens: 0,
        output_tokens: 0,
        total_tokens: total_tokens,
        model: request_model
      }
    rescue StandardError => e
      raise ProviderError, "DeepSeek streaming API call failed: #{e.message}"
    end

    def generate_embeddings(text)
      # DeepSeek doesn't have embeddings API yet
      # Return empty array or could use OpenAI as fallback
      raise NotImplementedError, "DeepSeek embeddings not available"
    end

    def metadata
      super.merge(
        api_url: API_URL,
        api_version: "v1"
      )
    end

    private

    def build_request_body(messages, settings, request_model, stream:)
      {
        model: request_model,
        messages: format_messages_for_api(messages),
        stream: stream,
        temperature: 1,
        max_tokens: 4096,
        response_format: { type: "text" }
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
          :top_logprobs,
          :thinking,
          :stream_options
        )
      )
    end

    def call_api(endpoint, body)
      uri = URI("#{API_URL}/#{endpoint}")

      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = true
      http.read_timeout = 60

      request = Net::HTTP::Post.new(uri)
      request["Content-Type"] = "application/json"
      request["Authorization"] = "Bearer #{@api_key}"
      request.body = body

      response = http.request(request)

      handle_api_error(response) unless response.is_a?(Net::HTTPSuccess)

      JSON.parse(response.body)
    end

    def call_streaming_api(endpoint, body, &)
      uri = URI("#{API_URL}/#{endpoint}")

      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = true
      http.read_timeout = 60

      request = Net::HTTP::Post.new(uri)
      request["Content-Type"] = "application/json"
      request["Authorization"] = "Bearer #{@api_key}"
      request.body = body

      http.request(request) do |response|
        handle_api_error(response) unless response.is_a?(Net::HTTPSuccess)

        response.read_body do |chunk|
          chunk.split("\n\n").each do |line|
            next if line.strip.empty?
            next unless line.start_with?("data: ")

            data_str = line.sub(/^data: /, "")
            next if data_str == "[DONE]"

            begin
              data = JSON.parse(data_str)
              yield data if block_given?
            rescue JSON::ParserError
              # Skip invalid JSON
              next
            end
          end
        end
      end
    end

    def parse_completion_response(response)
      content = response.dig("choices", 0, "message", "content")
      tokens = response.dig("usage", "total_tokens") || 0
      input_tokens = response.dig("usage", "prompt_tokens") || 0
      output_tokens = response.dig("usage", "completion_tokens") || 0

      {
        content: content,
        input_tokens: input_tokens,
        output_tokens: output_tokens,
        total_tokens: tokens,
        model: response["model"] || model
      }
    end
  end
end
