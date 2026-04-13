#!/usr/bin/env ruby

require "json"
require "net/http"

# Clear old logs
AuditLog.delete_all

# Simulate Telegram webhook with test message
webhook_data = {
  update_id: 111222333,
  message: {
    message_id: 5,
    date: Time.now.to_i,
    chat: { id: 777, is_bot: false, first_name: "TestChat", type: "private" },
    from: { id: 777, is_bot: false, first_name: "TestChat" },
    text: "Test message from @nepobo_test channel"
  }
}

uri = URI("http://localhost:3000/webhooks/telegram/1")
http = Net::HTTP.new(uri.host, uri.port)
request = Net::HTTP::Post.new(uri.path)
request.body = webhook_data.to_json
request["Content-Type"] = "application/json"

puts "Sending webhook..."
response = http.request(request)
puts "Response: #{response.code}"

sleep 2

puts "\n" + "="*80
puts "AUDIT LOG TRACE WITH CHANNEL DIRECTIONS"
puts "="*80

AuditLog.order(:id).each do |log|
  puts "\n#{log.action}"
  puts "  -> inbound:  #{log.metadata['inbound_channel']}" if log.metadata['inbound_channel']
  puts "  -> outbound: #{log.metadata['outbound_channel']}" if log.metadata['outbound_channel']
end

puts "\n" + "="*80
