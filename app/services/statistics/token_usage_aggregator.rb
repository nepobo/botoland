# Service for aggregating and calculating token usage statistics
module Statistics
  class TokenUsageAggregator
    attr_reader :scope

    def initialize(scope)
      @scope = scope
    end

    # Get total token usage
    # @return [Hash]
    def total_usage
      {
        total_tokens: scope.sum(:total_tokens),
        input_tokens: scope.sum(:input_tokens),
        output_tokens: scope.sum(:output_tokens),
        embedding_tokens: scope.sum(:embedding_tokens),
        request_count: scope.count
      }
    end

    # Get usage grouped by provider
    # @return [Array<Hash>]
    def by_provider
      scope
        .group(:provider)
        .select(
          "provider",
          "SUM(total_tokens) as total_tokens",
          "SUM(input_tokens) as input_tokens",
          "SUM(output_tokens) as output_tokens",
          "COUNT(*) as request_count"
        )
        .order("total_tokens DESC")
        .map do |record|
          {
            provider: record.provider,
            total_tokens: record.total_tokens.to_i,
            input_tokens: record.input_tokens.to_i,
            output_tokens: record.output_tokens.to_i,
            request_count: record.request_count
          }
        end
    end

    # Get usage grouped by model
    # @return [Array<Hash>]
    def by_model
      scope
        .group(:provider, :model)
        .select(
          "provider",
          "model",
          "SUM(total_tokens) as total_tokens",
          "SUM(input_tokens) as input_tokens",
          "SUM(output_tokens) as output_tokens",
          "COUNT(*) as request_count"
        )
        .order("total_tokens DESC")
        .map do |record|
          {
            provider: record.provider,
            model: record.model,
            total_tokens: record.total_tokens.to_i,
            input_tokens: record.input_tokens.to_i,
            output_tokens: record.output_tokens.to_i,
            request_count: record.request_count
          }
        end
    end

    # Get usage grouped by channel
    # @return [Array<Hash>]
    def by_channel
      scope
        .group(:source_channel)
        .select(
          "source_channel",
          "SUM(total_tokens) as total_tokens",
          "COUNT(*) as request_count"
        )
        .order("total_tokens DESC")
        .map do |record|
          {
            channel: record.source_channel,
            total_tokens: record.total_tokens.to_i,
            request_count: record.request_count
          }
        end
    end

    # Get usage over time
    # @param period [Symbol] :day, :week, :month
    # @return [Array<Hash>]
    def over_time(period: :day)
      group_by_clause = case period
                        when :day
                          "DATE(occurred_at)"
                        when :week
                          "DATE_TRUNC('week', occurred_at)"
                        when :month
                          "DATE_TRUNC('month', occurred_at)"
                        else
                          "DATE(occurred_at)"
                        end

      scope
        .group(Arel.sql(group_by_clause))
        .select(
          "#{group_by_clause} as period",
          "SUM(total_tokens) as total_tokens",
          "SUM(input_tokens) as input_tokens",
          "SUM(output_tokens) as output_tokens",
          "COUNT(*) as request_count"
        )
        .order(period: :desc)
        .limit(30)
        .map do |record|
          {
            period: record.period.to_s,
            total_tokens: record.total_tokens.to_i,
            input_tokens: record.input_tokens.to_i,
            output_tokens: record.output_tokens.to_i,
            request_count: record.request_count
          }
        end
    end

    # Get statistics for a specific chatbot
    # @param chatbot [AiAgent]
    # @return [Hash]
    def self.for_ai_agent(ai_agent)
      aggregator = new(ai_agent.usage_events)

      {
        total: aggregator.total_usage,
        by_provider: aggregator.by_provider,
        by_model: aggregator.by_model,
        by_channel: aggregator.by_channel,
        timeline: aggregator.over_time(period: :day)
      }
    end

    # Get statistics for a workspace (all bots)
    # @param workspace [Workspace]
    # @return [Hash]
    def self.for_workspace(workspace)
      ai_agent_ids = workspace.ai_agents.pluck(:id)
      scope = UsageEvent.where(ai_agent_id: ai_agent_ids)
      aggregator = new(scope)

      {
        total: aggregator.total_usage,
        by_provider: aggregator.by_provider,
        by_channel: aggregator.by_channel,
        timeline: aggregator.over_time(period: :day),
        by_chatbot: workspace.ai_agents.map do |bot|
          {
            ai_agent_id: bot.id,
            ai_agent_name: bot.name,
            total_tokens: bot.usage_events.sum(:total_tokens)
          }
        end
      }
    end
  end
end
