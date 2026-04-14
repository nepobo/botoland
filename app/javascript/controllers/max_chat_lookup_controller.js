import { Controller } from "@hotwired/stimulus"

// Allows looking up Max messenger chat_id by title via GET /chats proxy.
// Usage: attach data-controller="max-chat-lookup" to a wrapper element,
// then use data-max-chat-lookup-target on the input field and button.
export default class extends Controller {
  static targets = ["input", "button", "results", "status"]
  static values  = { url: String }

  async lookup(event) {
    event.preventDefault()

    const query = this.inputTarget.value.trim().toLowerCase()
    this.showStatus("loading")

    try {
      const response = await fetch(this.urlValue, {
        headers: { "Accept": "application/json", "X-Requested-With": "XMLHttpRequest" }
      })
      const data = await response.json()

      if (data.error) {
        this.showStatus("error", data.error)
        return
      }

      const chats = data.chats || []
      const filtered = query
        ? chats.filter(c => c.title.toLowerCase().includes(query))
        : chats

      this.renderResults(filtered)
    } catch (err) {
      this.showStatus("error", err.message)
    }
  }

  select(event) {
    const chatId = event.currentTarget.dataset.chatId
    const title  = event.currentTarget.dataset.chatTitle
    this.inputTarget.value = chatId
    this.clearResults()
    this.showStatus("selected", title, chatId)
  }

  clearResults() {
    this.resultsTarget.innerHTML = ""
    this.resultsTarget.classList.add("hidden")
  }

  showStatus(state, label = "", chatId = "") {
    const el = this.statusTarget
    el.classList.remove("hidden")

    if (state === "loading") {
      el.className = "mt-2 text-sm text-gray-400"
      el.textContent = "⏳ Загрузка списка чатов..."
    } else if (state === "error") {
      el.className = "mt-2 text-sm text-red-400"
      el.textContent = `❌ Ошибка: ${label}`
    } else if (state === "selected") {
      el.className = "mt-2 text-sm text-green-400"
      el.textContent = `✓ Выбран чат «${label}» → ID: ${chatId}`
    }
  }

  renderResults(chats) {
    const container = this.resultsTarget
    container.innerHTML = ""

    if (chats.length === 0) {
      this.showStatus("error", "Чаты не найдены. Убедитесь, что бот добавлен в канал/чат.")
      container.classList.add("hidden")
      return
    }

    this.statusTarget.classList.add("hidden")
    container.classList.remove("hidden")

    const typeLabel = { chat: "Чат", channel: "Канал", dialog: "Диалог" }

    chats.forEach(chat => {
      const row = document.createElement("button")
      row.type = "button"
      row.dataset.chatId    = chat.chat_id
      row.dataset.chatTitle = chat.title
      row.dataset.action    = "click->max-chat-lookup#select"

      const typeTag = typeLabel[chat.type] || chat.type || ""
      const count   = chat.participants_count ? ` · ${chat.participants_count} участн.` : ""
      const status  = chat.status !== "active" ? ` ⚠️ ${chat.status}` : ""

      row.className = "w-full text-left px-4 py-3 hover:bg-gray-600 border-b border-gray-700 last:border-0 transition"
      row.innerHTML = `
        <div class="flex items-center justify-between gap-3">
          <div>
            <span class="text-white font-medium">${this.escape(chat.title)}</span>
            <span class="ml-2 text-xs text-gray-400">${this.escape(typeTag)}${count}${status}</span>
          </div>
          <code class="text-green-400 text-xs shrink-0">${chat.chat_id}</code>
        </div>
      `
      container.appendChild(row)
    })
  }

  escape(str) {
    const d = document.createElement("div")
    d.appendChild(document.createTextNode(str))
    return d.innerHTML
  }
}
