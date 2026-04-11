---
name: Botoland Project Rules
description: Project-specific rules for working with the Botoland SaaS chatbot platform
applyTo: "**"
---

# Botoland Project Instructions

## Development Environment

### Docker-First Workflow
- **ALWAYS run and test code inside Docker containers**
- Use `docker-compose up` for starting the application
- Run Rails commands via Docker: `docker-compose exec web bin/rails <command>`
- Run tests in Docker: `docker-compose exec web bin/rails test`
- Database migrations: `docker-compose exec web bin/rails db:migrate`
- Console access: `docker-compose exec web bin/rails console`
- Do NOT run commands directly on the host machine unless explicitly requested

### Container Management
- Check running containers: `docker-compose ps`
- View logs: `docker-compose logs -f <service>`
- Restart services: `docker-compose restart <service>`
- Rebuild after Gemfile changes: `docker-compose build`

## Internationalization (i18n)

### Bilingual Requirements
- **ALL user-facing forms, labels, and messages MUST have BOTH Russian and English translations**
- Translation files location: `config/locales/`
- Russian translations: `config/locales/ru.yml`
- English translations: `config/locales/en.yml`
- Use I18n.t() for all user-facing text
- Never hardcode user-facing strings in views or controllers

### Translation Structure
```yaml
# config/locales/en.yml
en:
  models:
    chatbot: "Chatbot"
    workspace: "Workspace"
  actions:
    create: "Create"
    edit: "Edit"

# config/locales/ru.yml
ru:
  models:
    chatbot: "Чат-бот"
    workspace: "Рабочее пространство"
  actions:
    create: "Создать"
    edit: "Редактировать"
```

## Code Quality Standards

### Comments and Documentation
- **ALL code comments MUST be in English only**
- Document complex business logic and algorithms
- Use YARD-style documentation for methods:
```ruby
# Calculate token usage aggregated by provider
# @param workspace [Workspace] The workspace to aggregate for
# @return [Hash] Aggregated statistics by provider
def self.for_workspace(workspace)
  # implementation
end
```

### Variable and Method Naming
- Use English for all identifiers (variables, methods, classes, modules)
- Follow Rails naming conventions
- Use descriptive names that convey intent

## Architecture Patterns

### Domain Model
- Workspace-centric architecture (one workspace → many bots)
- Each chatbot has its own knowledge base, statistics, and channels
- Versioning system for bot configurations with rollback capability
- Bot lifecycle: draft → test → published → archived

### Key Entities
- `Workspace` - top-level container for bots
- `Chatbot` - individual bot with versioning
- `ChatbotDocument` - RAG documents (5MB max, stored as text in PostgreSQL)
- `ChatbotDocumentChunk` - vector embeddings for RAG
- `UsageEvent` - token usage tracking
- `Conversation` and `Message` - chat history
- `AuditLog` - audit trail for critical actions

### Service Objects
- Place service objects in `app/services/`
- Use namespaces for organization (e.g., `Statistics::`, `AiProviders::`, `Rag::`)
- Keep controllers thin, move business logic to services

## Database Guidelines

### PostgreSQL-Specific
- Use pgvector for embeddings storage
- Be careful with GROUP BY clauses - include all non-aggregated columns
- Use Arel.sql() for custom SQL expressions in queries
- Reference aliased aggregate columns as strings in ORDER BY: `.order("total_tokens DESC")`

### Migrations
- Always run migrations in Docker: `docker-compose exec web bin/rails db:migrate`
- Add indexes for foreign keys and frequently queried fields
- Include both `up` and `down` methods when needed

## Testing

### Test Execution
- Run all tests in Docker: `docker-compose exec web bin/rails test`
- Run specific test: `docker-compose exec web bin/rails test test/models/chatbot_test.rb`
- Ensure tests pass before committing changes

## Security and Privacy

### Document Storage
- RAG documents stored as text in PostgreSQL (not files)
- 5MB maximum size per document
- Validate size BEFORE indexing and reject oversized documents
- Extract text content from uploaded files before storage

### Logging Policies
- Support three modes: full_logging, masked_logging, logging_disabled
- In masked_logging: mask PII before saving
- In logging_disabled: store only technical metadata, no message text

## Git Workflow

### Commit Messages
- Write commit messages in English
- Use conventional commits format when possible
- Be descriptive about what changed and why

## Additional Notes

- This is a Ruby on Rails 8 application
- Uses Tailwind CSS for styling
- Background jobs via Sidekiq
- Authentication via Devise
- Authorization via Pundit
- Supports multiple AI providers (OpenAI, Gemini, Yandex GPT, DeepSeek)
