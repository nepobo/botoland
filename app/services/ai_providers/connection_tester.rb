module AiProviders
  class ConnectionTester
    attr_reader :connection

    def initialize(connection)
      @connection = connection
    end

    def call
      provider = ConnectionRegistry.resolve(
        provider: connection.provider_key,
        model: connection.default_model.presence || ProviderFactory.default_model(connection.provider_key),
        **connection.connection_options
      )

      result = provider.generate(
        messages: [{ role: "user", content: "Reply with OK" }],
        settings: { temperature: 0, max_tokens: 16 }
      )

      connection.update!(
        last_test_status: :test_passed,
        last_tested_at: Time.current,
        last_test_error: nil
      )

      {
        ok: true,
        message: result[:content].to_s.truncate(120)
      }
    rescue StandardError => e
      connection.update(
        last_test_status: :test_failed,
        last_tested_at: Time.current,
        last_test_error: e.message
      )

      {
        ok: false,
        message: e.message
      }
    end
  end
end
