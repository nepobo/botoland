# Verbose AI debug logging for startup diagnostics
if Rails.env.development? || ENV["VERBOSE_AI_DEBUG"] == "1"
  Rails.application.config.after_initialize do
    begin
      connection_summaries = AiAgentConnection.order(:provider_key).map do |connection|
        "#{connection.provider_key}(id=#{connection.id}, active=#{connection.active?}, blocked=#{connection.blocked?}, default_model=#{connection.default_model.inspect}, last_test_status=#{connection.last_test_status})"
      end

      agent_summaries = AiAgent.includes(:workspace).order(:id).limit(50).map do |agent|
        "#{agent.id}:#{agent.name.inspect} workspace=#{agent.workspace_id} status=#{agent.status} provider=#{agent.ai_provider.inspect} model=#{agent.ai_model.inspect} kb=#{agent.knowledge_base_id.inspect} active_version=#{agent.active_version_id.inspect}"
      end

      Rails.logger.info("[AI_DEBUG][Boot] startup summary connections=#{connection_summaries.presence || ['none']}")
      Rails.logger.info("[AI_DEBUG][Boot] startup summary ai_agents=#{agent_summaries.presence || ['none']}")
    rescue ActiveRecord::NoDatabaseError, ActiveRecord::StatementInvalid => e
      Rails.logger.warn("[AI_DEBUG][Boot] skipped startup summary error=#{e.class}: #{e.message}")
    end
  end
end
