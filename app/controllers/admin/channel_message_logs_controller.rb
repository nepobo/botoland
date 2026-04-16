module Admin
  class ChannelMessageLogsController < ApplicationController
    before_action :authenticate_user!
    before_action :require_platform_admin!

    def index
      @channels = ChatbotChannel.includes(:ai_agent).order(created_at: :desc).limit(200)
      @ai_agents = AiAgent.order(:name).limit(200)

      @logs = AuditLog
              .where("action LIKE ?", "channel_message.%")
              .includes(:workspace, :auditable)
              .order(occurred_at: :desc)

      @logs = @logs.where("metadata ->> 'provider' = ?", params[:provider]) if params[:provider].present?
      @logs = @logs.where("metadata ->> 'ai_agent_id' = ?", params[:ai_agent_id].to_s) if params[:ai_agent_id].present?
      @logs = @logs.where("metadata ->> 'channel_id' = ?", params[:channel_id].to_s) if params[:channel_id].present?
      if params[:conversation_id].present?
        @logs = @logs.where("metadata ->> 'conversation_id' = ?",
                            params[:conversation_id].to_s)
      end

      if params[:status] == "failed"
        @logs = @logs.where("action LIKE ? OR action LIKE ?", "%failed", "%error")
      elsif params[:status] == "ok"
        @logs = @logs.where("action LIKE ?", "%reply_sent")
      end

      @logs = @logs.limit(300)
    end
  end
end
