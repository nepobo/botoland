# This file should ensure the existence of records required to run the application in every environment (production,
# development, test). The code here should be idempotent so that it can be executed at any point in every environment.
# The data can then be loaded with the bin/rails db:seed command (or created alongside the database with db:setup).

Rails.logger.debug "🌱 Seeding database..."
default_password = ENV.fetch("SEED_DEFAULT_PASSWORD", "password123")

# Create platform admin user
admin = User.find_or_initialize_by(email: "admin@botoland.example") do |u|
  u.first_name = "Platform"
  u.last_name = "Administrator"
  u.password = default_password
  u.password_confirmation = default_password
  u.platform_admin = true
  u.confirmed_at = Time.current
end

if admin.new_record?
  admin.save!
  Rails.logger.debug { "✅ Created platform admin: #{admin.email}" }
else
  Rails.logger.debug { "ℹ️  Platform admin already exists: #{admin.email}" }
end

if Rails.env.production?
  Rails.logger.debug "✅ Production seed completed: admin user only"
else
  # Demo regular user
  demo_user = User.find_or_initialize_by(email: "demo@botoland.example") do |u|
    u.first_name = "Demo"
    u.last_name = "User"
    u.password = default_password
    u.password_confirmation = default_password
    u.confirmed_at = Time.current
  end

  if demo_user.new_record?
    demo_user.save!
    Rails.logger.debug { "✅ Created demo user: #{demo_user.email}" }
  else
    Rails.logger.debug { "ℹ️  Demo user already exists: #{demo_user.email}" }
  end

  # Additional test users
  alice = User.find_or_initialize_by(email: "alice@example.com") do |u|
    u.first_name = "Alice"
    u.last_name = "Johnson"
    u.password = default_password
    u.password_confirmation = default_password
    u.confirmed_at = Time.current
  end
  alice.save! if alice.new_record?
  Rails.logger.debug alice.new_record? ? "✅ Created user: alice@example.com" : "ℹ️  User exists: alice@example.com"

  bob = User.find_or_initialize_by(email: "bob@example.com") do |u|
    u.first_name = "Bob"
    u.last_name = "Smith"
    u.password = default_password
    u.password_confirmation = default_password
    u.confirmed_at = Time.current
  end
  bob.save! if bob.new_record?
  Rails.logger.debug bob.new_record? ? "✅ Created user: bob@example.com" : "ℹ️  User exists: bob@example.com"

  carol = User.find_or_initialize_by(email: "carol@example.com") do |u|
    u.first_name = "Carol"
    u.last_name = "Williams"
    u.password = default_password
    u.password_confirmation = default_password
    u.confirmed_at = Time.current
  end
  carol.save! if carol.new_record?
  Rails.logger.debug carol.new_record? ? "✅ Created user: carol@example.com" : "ℹ️  User exists: carol@example.com"

  david = User.find_or_initialize_by(email: "david@example.com") do |u|
    u.first_name = "David"
    u.last_name = "Brown"
    u.password = default_password
    u.password_confirmation = default_password
    u.confirmed_at = Time.current
  end
  david.save! if david.new_record?
  Rails.logger.debug david.new_record? ? "✅ Created user: david@example.com" : "ℹ️  User exists: david@example.com"

  # Demo workspace
  workspace = Workspace.find_or_initialize_by(slug: "demo-workspace") do |w|
    w.name = "Demo Workspace"
    w.owner = demo_user
  end

  if workspace.new_record?
    workspace.save!
    Rails.logger.debug { "✅ Created demo workspace: #{workspace.name}" }
  else
    Rails.logger.debug { "ℹ️  Demo workspace already exists: #{workspace.name}" }
  end

  # Add team members to demo workspace
  unless workspace.workspace_memberships.exists?(user: alice)
    workspace.workspace_memberships.create!(user: alice, role: :workspace_admin)
    Rails.logger.debug "✅ Added Alice as workspace admin to Demo Workspace"
  end

  unless workspace.workspace_memberships.exists?(user: bob)
    workspace.workspace_memberships.create!(user: bob, role: :operator)
    Rails.logger.debug "✅ Added Bob as operator to Demo Workspace"
  end

  # Alice's workspace
  alice_workspace = Workspace.find_or_initialize_by(slug: "alice-workspace") do |w|
    w.name = "Alice's Workspace"
    w.owner = alice
  end

  if alice_workspace.new_record?
    alice_workspace.save!
    Rails.logger.debug { "✅ Created Alice's workspace: #{alice_workspace.name}" }
  else
    Rails.logger.debug { "ℹ️  Alice's workspace already exists: #{alice_workspace.name}" }
  end

  # Add Carol as workspace admin to Alice's workspace
  unless alice_workspace.workspace_memberships.exists?(user: carol)
    alice_workspace.workspace_memberships.create!(user: carol, role: :workspace_admin)
    Rails.logger.debug "✅ Added Carol as workspace admin to Alice's Workspace"
  end

  # Bob's workspace
  bob_workspace = Workspace.find_or_initialize_by(slug: "bob-workspace") do |w|
    w.name = "Bob's Workspace"
    w.owner = bob
  end

  if bob_workspace.new_record?
    bob_workspace.save!
    Rails.logger.debug { "✅ Created Bob's workspace: #{bob_workspace.name}" }
  else
    Rails.logger.debug { "ℹ️  Bob's workspace already exists: #{bob_workspace.name}" }
  end

  # Add David as operator to Bob's workspace
  unless bob_workspace.workspace_memberships.exists?(user: david)
    bob_workspace.workspace_memberships.create!(user: david, role: :operator)
    Rails.logger.debug "✅ Added David as operator to Bob's Workspace"
  end

  # Demo chatbot
  chatbot = AiAgent.find_or_initialize_by(workspace: workspace, slug: "demo-bot") do |bot|
    bot.name = "Demo Bot"
    bot.description = "A demonstration chatbot for testing"
    bot.ai_provider = "openai"
    bot.ai_model = "gpt-4"
    bot.status = :draft
    bot.logging_mode = :full_logging
  end

  if chatbot.new_record?
    chatbot.save!
    Rails.logger.debug { "✅ Created demo chatbot: #{chatbot.name}" }

    # Create initial bot version
    version = ChatbotVersion.create!(
      ai_agent: chatbot,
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
    Rails.logger.debug "✅ Created initial bot version"
  else
    Rails.logger.debug { "ℹ️  Demo chatbot already exists: #{chatbot.name}" }
  end

  # Alice's chatbot
  alice_bot = AiAgent.find_or_initialize_by(workspace: alice_workspace, slug: "support-bot") do |bot|
    bot.name = "Support Bot"
    bot.description = "Customer support assistant"
    bot.ai_provider = "openai"
    bot.ai_model = "gpt-4"
    bot.status = :test
    bot.logging_mode = :masked_logging
  end

  if alice_bot.new_record?
    alice_bot.save!
    Rails.logger.debug { "✅ Created Alice's chatbot: #{alice_bot.name}" }

    version = ChatbotVersion.create!(
      ai_agent: alice_bot,
      user: alice,
      version_number: 1,
      system_prompt: "You are a customer support assistant. Be professional and helpful.",
      model_settings: { temperature: 0.5, max_tokens: 800 },
      change_reason: "Initial version",
      active: true
    )

    alice_bot.update!(active_version: version)
    Rails.logger.debug "✅ Created Alice's bot version"
  end

  # Bob's chatbot
  bob_bot = AiAgent.find_or_initialize_by(workspace: bob_workspace, slug: "qa-bot") do |bot|
    bot.name = "Q&A Bot"
    bot.description = "Question answering bot"
    bot.ai_provider = "openai"
    bot.ai_model = "gpt-4"
    bot.status = :draft
    bot.logging_mode = :full_logging
  end

  if bob_bot.new_record?
    bob_bot.save!
    Rails.logger.debug { "✅ Created Bob's chatbot: #{bob_bot.name}" }

    version = ChatbotVersion.create!(
      ai_agent: bob_bot,
      user: bob,
      version_number: 1,
      system_prompt: "You are a knowledgeable Q&A assistant.",
      model_settings: { temperature: 0.3, max_tokens: 1500 },
      change_reason: "Initial version",
      active: true
    )

    bob_bot.update!(active_version: version)
    Rails.logger.debug "✅ Created Bob's bot version"
  end

  # Demo channels for testing
  # Telegram channel (draft status with polling mode for development)
  telegram_channel = ChatbotChannel.find_or_initialize_by(
    ai_agent: chatbot,
    provider: :telegram
  ) do |channel|
    channel.name = "Development Telegram Bot"
    channel.status = :draft
    channel.connection_mode = :polling # Use polling for development
    channel.settings = {
      "bot_token" => "DEMO_TELEGRAM_TOKEN_REPLACE_ME"
    }
  end

  if telegram_channel.new_record?
    telegram_channel.save!
    Rails.logger.debug "✅ Created Telegram test channel (draft, polling mode)"
  end

  # VK channel (active status)
  vk_channel = ChatbotChannel.find_or_initialize_by(
    ai_agent: alice_bot,
    provider: :vk
  ) do |channel|
    channel.name = "VK Community Bot"
    channel.status = :active
    channel.external_identifier = "group_12345"
    channel.settings = {
      "access_token" => "DEMO_VK_TOKEN_REPLACE_ME",
      "secret_key" => "demo_secret_key",
      "confirmation_code" => "demo_code"
    }
  end

  if vk_channel.new_record?
    vk_channel.save!
    Rails.logger.debug "✅ Created VK test channel (active)"
  end

  # Max Messenger channel (blocked status)
  max_channel = ChatbotChannel.find_or_initialize_by(
    ai_agent: bob_bot,
    provider: :maxim
  ) do |channel|
    channel.name = "Max Messenger Support"
    channel.status = :blocked
    channel.settings = {
      "api_key" => "DEMO_MAX_API_KEY_REPLACE_ME"
    }
  end

  if max_channel.new_record?
    max_channel.save!
    Rails.logger.debug "✅ Created Max Messenger test channel (blocked)"
  end
end

Rails.logger.debug "🎉 Seeding complete!"
Rails.logger.debug ""
Rails.logger.debug "=" * 60
Rails.logger.debug "Platform Admin credentials:"
Rails.logger.debug "  Email:    admin@botoland.example"
Rails.logger.debug { "  Password: #{default_password}" }

unless Rails.env.production?
  Rails.logger.debug ""
  Rails.logger.debug { "Test User Credentials (all passwords: #{default_password}):" }
  Rails.logger.debug "-" * 60
  Rails.logger.debug "Demo User (Workspace Owner):"
  Rails.logger.debug "  Email:    demo@botoland.example"
  Rails.logger.debug ""
  Rails.logger.debug "Alice Johnson (Has own workspace + Workspace Admin in Demo):"
  Rails.logger.debug "  Email:    alice@example.com"
  Rails.logger.debug ""
  Rails.logger.debug "Bob Smith (Has own workspace + Operator in Demo):"
  Rails.logger.debug "  Email:    bob@example.com"
  Rails.logger.debug ""
  Rails.logger.debug "Carol Williams (Workspace Admin in Alice's workspace):"
  Rails.logger.debug "  Email:    carol@example.com"
  Rails.logger.debug ""
  Rails.logger.debug "David Brown (Operator in Bob's workspace):"
  Rails.logger.debug "  Email:    david@example.com"
  Rails.logger.debug "=" * 60
  Rails.logger.debug ""
  Rails.logger.debug "Workspaces created:"
  Rails.logger.debug "  - Demo Workspace (owner: demo@botoland.example)"
  Rails.logger.debug "  - Alice's Workspace (owner: alice@example.com)"
  Rails.logger.debug "  - Bob's Workspace (owner: bob@example.com)"
  Rails.logger.debug ""
  Rails.logger.debug "AI Agents created:"
  Rails.logger.debug "  - Demo Bot (Demo Workspace, status: draft)"
  Rails.logger.debug "  - Support Bot (Alice's Workspace, status: test)"
  Rails.logger.debug "  - Q&A Bot (Bob's Workspace, status: draft)"
  Rails.logger.debug "=" * 60
end
