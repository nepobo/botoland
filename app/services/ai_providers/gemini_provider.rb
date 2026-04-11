# frozen_string_literal: true

module AiProviders
  # Google Gemini AI provider implementation
  class GeminiProvider < BaseProvider
    API_URL = "https://generativelanguage.googleapis.com/v1beta"

    def initialize(model:, api_key:, **)
      super(model: model.presence || "gemini-1.5-flash", api_key: api_key)
      raise ArgumentError, "Gemini API key is required" if @api_key.blank?
    end

    def generate(messages:, settings: {})
      request_model = settings[:model] || model
      temperature = settings[:temperature] || 0.7
      max_tokens = settings[:max_tokens] || 4096

      # Convert messages to Gemini format
      contents = messages.map do |msg|
        {
          role: msg[:role] == "assistant" ? "model" : "user",
          parts: [{ text: msg[:content] }]
        }
      end

      request_body = {
        contents: contents,
        generationConfig: {
          temperature: temperature,
          maxOutputTokens: max_tokens
        }
      }.to_json

      response = call_api(
        "models/#{request_model}:generateContent",
        request_body
      )

      parse_completion_response(response)
    rescue StandardError => e
      handle_error(e, "Gemini API")
    end

    def stream(messages:, settings: {}, &block)
      # Streaming not yet implemented for Gemini
      # Fall back to non-streaming for now
      result = generate(messages: messages, settings: settings)
      yield result[:content] if block_given?
      result
    end

    def generate_embeddings(text)
      embedding_model = "text-embedding-004"

      request_body = {
        model: "models/#{embedding_model}",
        content: {
          parts: [{ text: text }]
        }
      }.to_json

      response = call_api("models/#{embedding_model}:embedContent", request_body)
      parse_embedding_response(response)
    rescue StandardError => e
      handle_error(e, "Gemini Embeddings API")
    end

    def embeddings_supported?
      true
    end

    private

    def call_api(endpoint, body)
      uri = URI("#{API_URL}/#{endpoint}?key=#{@api_key}")

      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = true
      http.read_timeout = 60

      request = Net::HTTP::Post.new(uri)
      request["Content-Type"] = "application/json"
      request.body = body

      response = http.request(request)

      raise "API request failed: #{response.code} #{response.message}" unless response.is_a?(Net::HTTPSuccess)

      JSON.parse(response.body)
    end

    def parse_completion_response(response)
      content = response.dig("candidates", 0, "content", "parts", 0, "text")
      token_count = response.dig("usageMetadata", "totalTokenCount") || 0
      input_tokens = response.dig("usageMetadata", "promptTokenCount") || 0
      output_tokens = response.dig("usageMetadata", "candidatesTokenCount") || 0

      {
        content: content,
        input_tokens: input_tokens,
        output_tokens: output_tokens,
        total_tokens: token_count,
        model: model
      }
    end

    def parse_embedding_response(response)
      values = response.dig("embedding", "values") || []

      {
        embedding: values,
        model: "text-embedding-004",
        dimensions: values.length
      }
    end
  end
end
