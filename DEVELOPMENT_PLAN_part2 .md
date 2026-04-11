## Plan: SaaS platform for AI chatbots

Разработать SaaS-платформу на Ruby on Rails 8 для создания AI-чат-ботов с отдельной RAG-базой знаний на уровне бота внутри рабочего пространства, режимами test и published, интеграциями Telegram, VK и Max messenger, обязательным кабинетом администратора и версионированием конфигурации бота с возможностью отката. В рамках одного рабочего пространства пользователь может создавать и сопровождать несколько ботов с независимыми настройками, версиями, каналами и статистикой использования. Рекомендуемый подход: сначала собрать устойчивый MVP вокруг рабочего пространства, бота, тестового чата, статистики использования токенов и админки, а расширение провайдеров, каналов и аналитики делать поверх этой модели.

**Steps**
1. Phase 1. Product foundation and domain model.
Определить ключевые сущности: workspace, workspace membership, chatbot, chatbot knowledge base, chatbot channel, conversation, message, usage event, audit log, admin actor. Зафиксировать, что одно рабочее пространство может содержать несколько ботов. Каждый бот принадлежит рабочему пространству и имеет собственную базу знаний, собственную статистику использования и собственные каналы публикации.

2. Phase 1. Access model and roles.
Спроектировать роли owner/admin/member внутри рабочего пространства и отдельную роль platform admin для административного кабинета. Разделить права на управление ботами, документами, статистикой и каналами. Добавить аудит критичных действий пользователей и администраторов.

3. Phase 1. Bot lifecycle, versioning and environments.
Ввести жизненный цикл бота со статусами draft, test, published, archived. Зафиксировать переходы между статусами. В режиме test бот доступен только в личном кабинете и внутреннем тестовом чате. В режиме published бот может принимать внешний трафик из Telegram, VK и Max messenger. Перед публикацией бот должен пройти проверки: выбрана модель, базовая конфигурация валидна, RAG готов, канал можно подключить. Дополнительно ввести версионирование конфигурации бота: каждая значимая смена system prompt, model settings, набора документов, индекса RAG и публикационного состояния создаёт новую версию. Версия хранит snapshot prompt, параметры модели, ссылку на knowledge base revision, автора, причину изменения и признаки active/published. Предусмотрен безопасный rollback на любую предыдущую версию без потери истории.

4. Phase 1. Logging and privacy controls.
Добавить на уровень бота режим хранения логов:
- full logging
- masked logging
- logging disabled

В masked logging маскировать персональные и чувствительные данные до сохранения. В logging disabled не хранить тексты сообщений вообще, а сохранять только технические метаданные, необходимые для мониторинга и статистики использования. Отдельно описать retention policy, удаление данных и экспорт.

5. Phase 2. Rails application skeleton and infrastructure.
Поднять Rails 8 приложение с PostgreSQL, Redis, Sidekiq, Tailwind CSS, Active Storage и Docker Compose. Сразу добавить pgvector, фоновые задачи для документов и health endpoints. Подготовить development, test, staging.

6. Phase 2. Database schema and migrations.
Создать схему данных с таблицами: users, workspaces, workspace_memberships, chatbots, chatbot_versions, knowledge_base_revisions, chatbot_documents, chatbot_document_chunks, chatbot_channels, conversations, messages, usage_events, audit_logs, админские роли или отдельные админские сущности. Для RAG-документов хранить исходное содержимое в PostgreSQL в текстовом формате, добавить поля content_text и file_size_bytes и ограничить размер одного документа 5 МБ на уровне валидаций и бизнес-логики. Добавить на chatbot поля active_version_id и published_version_id для управления рабочей и опубликованной версиями отдельно. Сразу предусмотреть индексы по workspace_id, chatbot_id, version_number, status, provider, created_at и векторные индексы для RAG.

7. Phase 2. Authentication and authorization.
Реализовать Devise для аутентификации, Pundit для авторизации, инвайты в рабочее пространство, подтверждение email, восстановление пароля. Для админки использовать отдельный namespace и жёсткое ограничение доступа.

8. Phase 3. AI provider abstraction with future extensibility.
Создать единый слой AI-провайдеров с интерфейсом generate, stream, count_tokens, embeddings_supported. На старте поддержать OpenAI, Gemini, Yandex GPT и DeepSeek. Не фиксировать жёстко embedding dimension без версии модели: хранить provider, model, embedding_dimension и tokenizer_version.

9. Phase 3. Bot-scoped RAG.
Реализовать RAG как отдельную сущность, которую можно привязывать к любому из ботов. Пользователь может создавать их и осуществлять привязку. Документы RAG должны храниться в PostgreSQL в текстовом формате, а максимальный размер одного документа должен быть ограничен 5 МБ. При загрузке необходимо извлекать текст из файла, сохранять его в БД, валидировать лимит размера до индексации и отклонять документы, превышающие ограничение.

10. Phase 3. Chat orchestration and test console.
Собрать ChatService, который учитывает режим бота, RAG, модель и политику логирования, используя активную версию бота и связанную knowledge base revision. В режиме test чат доступен только в личном кабинете. В режиме published бот может работать и через внешний канал, и через тестовый чат. Внешние интеграции должны быть заблокированы для неопубликованных ботов.

11. Phase 3. Usage metering and token statistics.
Реализовать usage_events на каждый запрос/ответ с привязкой к chatbot_id, provider, model, input_tokens, output_tokens, embedding_tokens, total_tokens, source_channel. Подготовить агрегированную статистику по токенам отдельно для inference и embeddings.

12. Phase 4. User cabinet and workspace UI.
Построить UI рабочего пространства: список ботов, создание нескольких ботов в рамках одного workspace, карточка каждого бота, статус бота, потребление токенов, список документов, каналы подключения, участники workspace. В карточке бота явно показывать режим test/published и требования к публикации. Добавить раздел с историей версий, показывающей автора, причину изменения, активную и опубликованную версии. Предоставить UI для сравнения версий prompt и knowledge base revision, а также кнопку rollback с подтверждением.

13. Phase 4. Test chat and knowledge base inspection.
Сделать тестовый чат в личном кабинете с потоковыми ответами, историей, переключением модели, загрузкой документов и просмотром влияния RAG на ответ. Для masked logging показывать, как будет сохраняться сообщение. Для logging disabled явно показывать, что текст не сохраняется, но usage считается.

14. Phase 4. Token statistics UI per chatbot.
Добавить страницу статистики на уровне карточки бота: просмотр лимитов использования, истории потребления токенов, разбивки по моделям и каналам, а также сводных метрик по inference и embeddings. На уровне workspace показывать агрегированный обзор по всем ботам.


15. Phase 5. Telegram integration.
Реализовать подключение Telegram через bot token, webhook endpoint, дедупликацию update_id, сопоставление внешнего пользователя с conversation и защиту от обработки событий, если бот не в published. Подготовить onboarding и актуальную справку по BotFather, webhook setup и ограничениям Telegram.

16. Phase 5. VK integration.
Реализовать подключение VK через callback API, секрет подтверждения, дедупликацию событий, сопоставление внешнего пользователя с conversation и защиту от работы неопубликованного бота. Подготовить актуальную справку по созданию сообщества, токену, callback URL и проверке подключения.

17. Phase 5. Max messenger integration.
Реализовать подключение Max messenger через callback API, секрет подтверждения, дедупликацию событий, сопоставление внешнего пользователя с conversation и защиту от работы неопубликованного бота. Подготовить актуальную справку по созданию сообщества, токену, callback URL и проверке подключения.

18. Phase 5. Channel management UI.
Создать единый раздел каналов бота: Telegram, VK, Max messenger, статус подключения, health check, тест соединения, last delivery status, last inbound event, last outbound error. Поддержать сценарий easy connect через мастер подключения.

19. Phase 6. Admin cabinet.
Сделать обязательный административный кабинет платформы с возможностями:
- просмотр пользователей и рабочих пространств
- просмотр всех ботов и их статусов
- просмотр usage и статистики токенов
- просмотр webhook failures
- просмотр задач обработки документов
- просмотр системных ошибок и audit logs

Добавить безопасные действия:
- блокировка пользователя
- блокировка workspace
- отключение бота
- повторная обработка webhook
- повторный запуск индексации документа
- ручной перезапуск служебных операций

20. Phase 6. Observability and operational tooling.
Настроить структурированные логи, Sentry, мониторинг очередей, health checks, оповещения по ошибкам webhook и деградации AI-провайдеров. В админке добавить фильтры по provider, chatbot, workspace и document processing status.

21. Phase 7. Testing strategy.
Построить тестовую стратегию из unit, request, integration, system и contract tests. Обязательно покрыть:
- права доступа внутри workspace
- статусы test/published
- режимы логирования
- изоляцию RAG между ботами
- дедупликацию Telegram/VK/Max messenger событий
- masking pipeline
- usage metering и статистику токенов
- административные сценарии

Системные тесты должны покрывать полный путь: создать workspace, создать бота, загрузить документы, протестировать в test, перевести его в published, подключить Telegram, VK или Max messenger и получить сообщение из канала.

22. Phase 7. Delivery plan and scope boundaries.
Разделить поставку на две очереди.

MVP:
- workspace
- один бот
- test chat
- bot-scoped RAG
- logging modes
- admin cabinet
- Telegram
- VK
- Max messenger
- versioning и rollback конфигурации бота
- базовые тесты

Phase 2:
- расширенная аналитика
- richer onboarding
- расширенные справочные материалы
- расширенная админ-аналитика

**Relevant files**
- /home/nepobo/Myprojects/botoland/config/routes.rb — пользовательские маршруты, admin namespace, webhook endpoints
- /home/nepobo/Myprojects/botoland/app/models/workspace.rb — tenant-сущность
- /home/nepobo/Myprojects/botoland/app/models/workspace_membership.rb — роли в workspace
- /home/nepobo/Myprojects/botoland/app/models/chatbot.rb — бот, статус, модель, режим публикации, active_version_id и published_version_id
- /home/nepobo/Myprojects/botoland/app/models/chatbot_version.rb — снимки конфигурации бота: prompt, model settings, knowledge base revision, автор, причина, active/published маркеры
- /home/nepobo/Myprojects/botoland/app/models/knowledge_base_revision.rb — ревизии базы знаний для переиндексации и отката
- /home/nepobo/Myprojects/botoland/app/models/chatbot_document.rb — документы бота с текстовым содержимым в PostgreSQL и лимитом 5 МБ
- /home/nepobo/Myprojects/botoland/app/models/chatbot_document_chunk.rb — чанки и эмбеддинги
- /home/nepobo/Myprojects/botoland/app/models/chatbot_channel.rb — каналы Telegram/VK/Max messenger
- /home/nepobo/Myprojects/botoland/app/models/usage_event.rb — потребление токенов и статистика использования
- /home/nepobo/Myprojects/botoland/app/models/audit_log.rb — аудит действий
- /home/nepobo/Myprojects/botoland/app/services/chat_service.rb — центральная оркестрация чата, использует активную версию бота и связанную knowledge base revision
- /home/nepobo/Myprojects/botoland/app/services/chatbots/version_builder.rb — создание новой версии при изменении prompt, модели или RAG
- /home/nepobo/Myprojects/botoland/app/services/chatbots/version_rollback.rb — откат на предыдущую версию с переключением active/published state
- /home/nepobo/Myprojects/botoland/app/services/logging/message_redactor.rb — маскирование чувствительных данных
- /home/nepobo/Myprojects/botoland/app/services/rag/retrieval_service.rb — RAG в рамках одного бота
- /home/nepobo/Myprojects/botoland/app/services/statistics/token_usage_aggregator.rb — агрегация статистики использования токенов
- /home/nepobo/Myprojects/botoland/app/controllers/admin/ — кабинет администратора
- /home/nepobo/Myprojects/botoland/app/controllers/webhooks/telegram_controller.rb — Telegram webhook handling
- /home/nepobo/Myprojects/botoland/app/controllers/webhooks/vk_controller.rb — VK webhook handling
- /home/nepobo/Myprojects/botoland/app/controllers/webhooks/max_controller.rb — Max messenger webhook handling
- /home/nepobo/Myprojects/botoland/spec/system/ — системные сценарии пользователя и администратора

**Verification**
1. Проверить, что пользователь может создать workspace и несколько ботов внутри него, а права участников workspace корректно ограничивают доступ.
2. Проверить, что каждый бот имеет независимую статистику использования токенов и историю usage events.
3. Проверить, что документы одного бота не участвуют в ответах другого бота даже внутри одного workspace.
4. Проверить, что RAG-документы сохраняются в PostgreSQL в текстовом формате и что документы больше 5 МБ отклоняются до индексации.
5. Проверить, что бот в статусе test работает только в личном кабинете, а в published начинает обслуживать внешний канал.
6. Проверить три режима логирования: full, masked, disabled.
7. Проверить статистику токенов отдельно для prompt/completion и embeddings.
8. Проверить публикацию Telegram-бота и защиту от событий для unpublished бота.
9. Проверить публикацию VK и Max messenger ботов и защиту от событий для unpublished бота.
10. Проверить административный кабинет: usage, пользователи, боты, ошибки и безопасные ручные действия.
11. Запустить automated test suite и contract tests для внешних интеграций.
12. Проверить сохранение новых версий конфигурации при изменении prompt, model settings или knowledge base revision.
13. Проверить безопасный rollback на любую предыдущую версию с восстановлением prompt, параметров модели и RAG revision без влияния на историю usage.

**Decisions**
- В MVP включены: workspace, bot-scoped RAG, test/published, logging modes, admin cabinet, Telegram, VK и Max messenger.
- Во вторую очередь вынесены: расширенная аналитика, дополнительные каналы и расширенные справочные материалы.
- Логи подчиняются настройке бота и не должны ломать статистику использования токенов.
- RAG изолирован по chatbot_id.
- Документы RAG хранятся в PostgreSQL в текстовом формате, а размер одного документа ограничен 5 МБ.
- Внешние каналы работают только для published ботов.
- Версионирование охватывает system prompt, параметры модели и knowledge base revision на уровне конфигурации бота с возможностью безопасного отката без потери истории usage.

**Further Considerations**
1. Стоит ли добавить промежуточный статус ready_for_publish? Рекомендация: да, если нужен контроль качества перед публикацией.
2. Нужна ли дополнительная агрегация статистики по workspace поверх статистики отдельных ботов? Рекомендация: да, в виде обзорного dashboard без усложнения доменной модели.
3. Нужен ли администратору доступ к логам ботов с masked или disabled режимом? Рекомендация: только в рамках политики приватности, без обхода ограничений.


пусть все ключи для подключения к ИИ храняться в credential. Если их нет в credential для соответствующего агента ,то он не доступен для выбора и в интерфейсе админа должна выводиться справка, что нужно добавить ключи.