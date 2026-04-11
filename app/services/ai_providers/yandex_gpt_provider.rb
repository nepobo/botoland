# frozen_string_literal: true

module AiProviders
  # Yandex GPT provider implementation
  class YandexGptProvider < BaseProvider
    API_URL = "https://llm.api.cloud.yandex.net/foundationModels/v1"

    def initialize(model:, api_key:, folder_id: nil, **)
      super(model: model.presence || "yandexgpt-lite", api_key: api_key)
      @folder_id = folder_id || ENV["YANDEX_FOLDER_ID"] || Rails.application.credentials.dig(:yandex, :folder_id)

      raise ArgumentError, "Yandex API key is required" if @api_key.blank?
      raise ArgumentError, "Yandex folder ID is required" if @folder_id.blank?
    end

    def generate(messages:, settings: {})
      request_model = settings[:model] || model
      temperature = settings[:temperature] || 0.7
      max_tokens = settings[:max_tokens] || 2000

      request_body = {
        modelUri: "gpt://#{@folder_id}/#{request_model}/latest",
        completionOptions: {
          temperature: temperature,
          maxTokens: max_tokens
        },
        messages: messages.map { |msg| { role: msg[:role], text: msg[:content] } }
      }.to_json

      response = call_api("completion", request_body)
      parse_completion_response(response)
    rescue StandardError => e
      handle_error(e, "Yandex GPT API")
    end

    def stream(messages:, settings: {}, &block)
      # Streaming not yet implemented for Yandex GPT
      # Fall back to non-streaming for now
      result = generate(messages: messages, settings: settings)
      yield result[:content] if block_given?
      result
    end

    def generate_embeddings(text)
      embedding_model = "text-search-doc"

      request_body = {
        modelUri: "emb://#{@folder_id}/#{embedding_model}/latest",
        text: text
      }.to_json

      response = call_api("textEmbedding", request_body)
      parse_embedding_response(response)
    rescue StandardError => e
      handle_error(e, "Yandex Embeddings API")
    end

    def embeddings_supported?
      true
    end

    private

    def call_api(endpoint, body)
      uri = URI("#{API_URL}/#{endpoint}")

      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = true
      http.read_timeout = 60

      request = Net::HTTP::Post.new(uri)
      request["Content-Type"] = "application/json"
      request["Authorization"] = "Api-Key #{@api_key}"
      request["x-folder-id"] = @folder_id
      request.body = body

      response = http.request(request)

      raise "API request failed: #{response.code} #{response.message}" unless response.is_a?(Net::HTTPSuccess)

      JSON.parse(response.body)
    end

    def parse_completion_response(response)
      alternative = response.dig("result", "alternatives", 0)
      content = alternative&.dig("message", "text")

      tokens = response.dig("result", "usage", "totalTokens") || 0
      input_tokens = response.dig("result", "usage", "inputTextTokens") || 0
      output_tokens = response.dig("result", "usage", "completionTokens") || 0

      {
        content: content,
        input_tokens: input_tokens,
        output_tokens: output_tokens,
        total_tokens: tokens,
        model: response.dig("result", "modelVersion") || model
      }
    end

    def parse_embedding_response(response)
      values = response["embedding"] || []

      {
        embedding: values,
        model: "text-search-doc",
        dimensions: values.length
      }
    end
  end
end
