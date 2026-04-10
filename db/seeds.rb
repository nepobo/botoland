# This file should ensure the existence of records required to run the application in every environment (production,
# development, test). The code here should be idempotent so that it can be executed at any point in every environment.
# The data can then be loaded with the bin/rails db:seed command (or created alongside the database with db:setup).

puts "🌱 Seeding database..."

# Create platform admin user
admin = User.find_or_initialize_by(email: "admin@botoland.example") do |u|
  u.first_name = "Platform"
  u.last_name = "Administrator"
  u.password = "password123"
  u.password_confirmation = "password123"
  u.platform_admin = true
  u.confirmed_at = Time.current
end

if admin.new_record?
  admin.save!
  puts "✅ Created platform admin: #{admin.email}"
else
  puts "ℹ️  Platform admin already exists: #{admin.email}"
end

# Create demo workspace and bot (development/test only)
unless Rails.env.production?
  # Demo regular user
  demo_user = User.find_or_initialize_by(email: "demo@botoland.example") do |u|
    u.first_name = "Demo"
    u.last_name = "User"
    u.password = "password123"
    u.password_confirmation = "password123"
    u.confirmed_at = Time.current
  end

  if demo_user.new_record?
    demo_user.save!
    puts "✅ Created demo user: #{demo_user.email}"
  else
    puts "ℹ️  Demo user already exists: #{demo_user.email}"
  end

  # Demo workspace
  workspace = Workspace.find_or_initialize_by(slug: "demo-workspace") do |w|
    w.name = "Demo Workspace"
    w.owner = demo_user
  end

  if workspace.new_record?
    workspace.save!
    puts "✅ Created demo workspace: #{workspace.name}"
  else
    puts "ℹ️  Demo workspace already exists: #{workspace.name}"
  end

  # Demo chatbot
  chatbot = Chatbot.find_or_initialize_by(workspace: workspace, slug: "demo-bot") do |bot|
    bot.name = "Demo Bot"
    bot.description = "A demonstration chatbot for testing"
    bot.ai_provider = "openai"
    bot.ai_model = "gpt-4"
    bot.status = :draft
    bot.logging_mode = :full_logging
  end

  if chatbot.new_record?
    chatbot.save!
    puts "✅ Created demo chatbot: #{chatbot.name}"

    # Create initial bot version
    version = ChatbotVersion.create!(
      chatbot: chatbot,
      user: demo_user,
      version_number: 1,
      system_prompt: "You are a helpful assistant. Answer questions clearly and concisely.",
      model_settings: {
        temperature: 0.7,
        max_tokens: 1000
      },
      change_reason: "Initial version",
      active: true
    )

    chatbot.update!(active_version: version)
    puts "✅ Created initial bot version"
  else
    puts "ℹ️  Demo chatbot already exists: #{chatbot.name}"
  end
end

puts "🎉 Seeding complete!"
puts ""
puts "Platform Admin credentials:"
puts "  Email:    admin@botoland.example"
puts "  Password: password123"

unless Rails.env.production?
  puts ""
  puts "Demo User credentials:"
  puts "  Email:    demo@botoland.example"
  puts "  Password: password123"
end
