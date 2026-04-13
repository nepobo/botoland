module Admin
  class ChannelMessageLogsController < ApplicationController
    before_action :authenticate_user!
    before_action :require_platform_admin!

    def index
      @channels = ChatbotChannel.includes(:chatbot).order(created_at: :desc).limit(200)
      @chatbots = Chatbot.order(:name).limit(200)

      @logs = AuditLog
        .where("action LIKE ?", "channel_message.%")
        .includes(:workspace, :auditable)
        .order(occurred_at: :desc)

      @logs = @logs.where("metadata ->> 'provider' = ?", params[:provider]) if params[:provider].present?
      @logs = @logs.where("metadata ->> 'chatbot_id' = ?", params[:chatbot_id].to_s) if params[:chatbot_id].present?
      @logs = @logs.where("metadata ->> 'channel_id' = ?", params[:channel_id].to_s) if params[:channel_id].present?
      @logs = @logs.where("metadata ->> 'conversation_id' = ?", params[:conversation_id].to_s) if params[:conversation_id].present?

      if params[:status] == "failed"
        @logs = @logs.where("action LIKE ? OR action LIKE ?", "%failed", "%error")
      elsif params[:status] == "ok"
        @logs = @logs.where("action LIKE ?", "%reply_sent")
      end

      @logs = @logs.limit(300)
    end
  end
end
