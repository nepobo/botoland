class ChatbotStatisticsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_workspace_and_chatbot
  before_action :authorize_chatbot

  def show
    @period = params[:period] || "7d"
    @stats = Statistics::TokenUsageAggregator.for_ai_agent(@ai_agent, period: @period)
    @by_provider = Statistics::TokenUsageAggregator.by_provider(@ai_agent, period: @period)
    @by_channel = Statistics::TokenUsageAggregator.by_channel(@ai_agent, period: @period)
    @by_model = Statistics::TokenUsageAggregator.by_model(@ai_agent, period: @period)
    @daily_stats = Statistics::TokenUsageAggregator.daily_breakdown(@ai_agent, period: @period)
  end

  private

  def set_workspace_and_chatbot
    @workspace = Workspace.find(params[:workspace_id])
    @ai_agent = @workspace.ai_agents.find(params[:ai_agent_id])
  end

  def authorize_chatbot
    authorize @ai_agent
  end
end
