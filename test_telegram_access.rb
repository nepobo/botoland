#!/usr/bin/env ruby

require "json"
require "net/http"

channel = ChatbotChannel.find(1)
bot_token = channel.settings["bot_token"]

puts "\n" + "="*80
puts "TELEGRAM BOT DIAGNOSTICS"
puts "="*80

# 1. Test bot access
puts "\n[1] Bot Information (getMe)"
puts "-" * 80

uri = URI("https://api.telegram.org/bot#{bot_token}/getMe")
response = Net::HTTP.get_response(uri)
me = JSON.parse(response.body)

if me["ok"]
  bot = me["result"]
  puts "✓ Bot Name: #{bot['first_name']}"
  puts "✓ Bot Username: @#{bot['username']}"
  puts "✓ Bot ID: #{bot['id']}"
else
  puts "✗ Error: #{me['description']}"
  exit 1
end

# 2. Get all updates
puts "\n[2] All Available Updates (getUpdates)"
puts "-" * 80

uri = URI("https://api.telegram.org/bot#{bot_token}/getUpdates")
uri.query = URI.encode_www_form(limit: 100, timeout: 5)
response = Net::HTTP.get_response(uri)
updates_response = JSON.parse(response.body)

if updates_response["ok"]
  updates = updates_response["result"]
  puts "Total updates available: #{updates.count}"
  
  if updates.any?
    puts "\nLast 5 updates:"
    updates.last(5).each_with_index do |update, idx|
      puts "\n  Update #{idx + 1}:"
      puts "    ID: #{update['update_id']}"
      
      if update["message"]
        msg = update["message"]
        puts "    Type: MESSAGE"
        puts "    From: #{msg.dig('from', 'first_name')} (#{msg.dig('from', 'id')})"
        puts "    Chat: #{msg.dig('chat', 'type')} (#{msg.dig('chat', 'id')})"
        puts "    Text: #{msg['text'].truncate(50)}" if msg['text']
        puts "    Date: #{Time.at(msg['date']).strftime('%Y-%m-%d %H:%M:%S UTC')}"
      elsif update["channel_post"]
        msg = update["channel_post"]
        puts "    Type: CHANNEL_POST (from channel)"
        puts "    Chat: #{msg.dig('chat', 'type')} (#{msg.dig('chat', 'id')})"
        puts "    Text: #{msg['text'].truncate(50)}" if msg['text']
        puts "    Date: #{Time.at(msg['date']).strftime('%Y-%m-%d %H:%M:%S UTC')}"
      else
        puts "    Type: #{update.keys.first}"
      end
    end
  else
    puts "No updates received yet"
    puts "\nCurrent offset would be: 0"
  end
else
  puts "✗ Error: #{updates_response['description']}"
end

# 3. Check current configuration
puts "\n[3] Channel Configuration"
puts "-" * 80

puts "Channel ID: #{channel.id}"
puts "Channel Name: #{channel.name}"
puts "Inbound: #{channel.inbound_channel_name}"
puts "Outbound: #{channel.outbound_channel_name}"
puts "Connection Mode: #{channel.connection_mode}"
puts "Status: #{channel.status}"
puts "Last Poll At: #{channel.last_poll_at}"
puts "Last Update ID: #{channel.settings['last_update_id']}"

# 4. Important Notes
puts "\n[4] Important Notes"
puts "-" * 80

puts <<~TEXT
  ⚠️  IMPORTANT:
  
  Telegram Bot API getUpdates() receives messages from:
  ✓ Private chats with the bot
  ✓ Groups where the bot is a member
  ✗ Public channels (channel_post events require different setup)
  
  If you're trying to send messages from a channel like @nepobo_test:
  - The bot must be a MEMBER of that group chat
  - Or use a private/group chat instead
  
  Current setup:
  - Inbound channel: #{channel.inbound_channel_name}
  - This should be a GROUP or PRIVATE CHAT, not a PUBLIC CHANNEL
  
  To test polling:
  1. Send a message DIRECTLY to @#{bot['username']} bot
  2. Or invite bot to a group and send message there
  3. Check logs: docker-compose logs app | grep TelegramPollingJob
TEXT

puts "\n" + "="*80
