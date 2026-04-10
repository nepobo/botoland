# Botoland

Rails 8 application for a workspace-first AI bot platform with versioned bot configuration, PostgreSQL-backed RAG documents, and messenger integrations.

## Docker development

The project is configured to run in Docker with Rails and PostgreSQL.

### Start the stack

```bash
docker compose up --build
```

The application becomes available at `http://localhost:3000`.

### Run database tasks

```bash
docker compose run --rm app bin/rails db:prepare
docker compose run --rm app bin/rails db:migrate
```

### Seed the database

Create admin user and demo data (development only):

```bash
docker compose run --rm app bin/rails db:seed
```

**Admin credentials:**
- Email: `admin@botoland.example`
- Password: `password123`

**Demo user credentials (development/test only):**
- Email: `demo@botoland.example`
- Password: `password123`

### Run a Rails console

```bash
docker compose run --rm app bin/rails console
```

### Stop the stack

```bash
docker compose down
```

To remove PostgreSQL data as well:

```bash
docker compose down -v
```

## Notes

- PostgreSQL runs in the `db` service with pgvector extension enabled.
- Rails uses `DB_HOST`, `DB_PORT`, `POSTGRES_USER`, and `POSTGRES_PASSWORD` from the container environment.
- The Docker entrypoint waits for PostgreSQL and runs `db:prepare` automatically for `./bin/dev` and `bin/rails server`.
- Vector embeddings are stored using the `neighbor` gem, which provides Rails integration for pgvector.
- Vector columns use the native PostgreSQL `vector(1536)` type with proper Active Record serialization.
