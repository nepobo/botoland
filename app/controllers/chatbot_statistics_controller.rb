class ChatbotStatisticsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_workspace_and_chatbot
  before_action :authorize_chatbot

  def show
    @period = params[:period] || "7d"
    @stats = Statistics::TokenUsageAggregator.for_chatbot(@chatbot, period: @period)
    @by_provider = Statistics::TokenUsageAggregator.by_provider(@chatbot, period: @period)
    @by_channel = Statistics::TokenUsageAggregator.by_channel(@chatbot, period: @period)
    @by_model = Statistics::TokenUsageAggregator.by_model(@chatbot, period: @period)
    @daily_stats = Statistics::TokenUsageAggregator.daily_breakdown(@chatbot, period: @period)
  end

  private

  def set_workspace_and_chatbot
    @workspace = Workspace.find(params[:workspace_id])
    @chatbot = @workspace.chatbots.find(params[:chatbot_id])
  end

  def authorize_chatbot
    authorize @chatbot
  end
end
