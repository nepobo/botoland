import { Controller } from "@hotwired/stimulus"

// Stimulus controller for the test chat page.
// Handles form submission via fetch (turbo-stream), typing indicator,
// Enter-to-send, textarea auto-clear and auto-scroll.
export default class extends Controller {
  static targets = ["messages", "form", "input", "typingIndicator", "submitBtn"]

  connect() {
    this.scrollToBottom()
  }

  // Intercept form submit — send via fetch and apply turbo-stream response
  async submit(event) {
    event.preventDefault()

    const input = this.inputTarget
    const content = input.value.trim()
    if (!content) return

    const form = this.formTarget
    const formData = new FormData(form)

    // Clear textarea immediately so the user can start typing the next message
    input.value = ""
    input.style.height = "auto"

    this.showTyping()
    this.disableForm()

    try {
      const response = await fetch(form.action, {
        method: "POST",
        headers: {
          Accept: "text/vnd.turbo-stream.html, text/html, application/xhtml+xml",
          "X-CSRF-Token": this.csrfToken,
        },
        body: formData,
      })

      if (response.ok) {
        const html = await response.text()
        // Let Turbo apply the stream actions (append messages, update RAG debug, etc.)
        Turbo.renderStreamMessage(html)
        // Give Turbo a tick to paint, then scroll
        requestAnimationFrame(() => this.scrollToBottom())
      } else {
        const contentType = response.headers.get("Content-Type") || ""
        if (contentType.includes("turbo-stream")) {
          // Server returned a turbo-stream error partial — let Turbo render it
          const html = await response.text()
          Turbo.renderStreamMessage(html)
        } else {
          // Non-turbo error (e.g. raw 500 page) — show a generic message
          this.showError(`Request failed (${response.status}). Please try again.`)
        }
      }
    } catch (err) {
      this.showError(err.message)
    } finally {
      this.hideTyping()
      this.enableForm()
      input.focus()
    }
  }

  // Send on Enter key; Shift+Enter inserts a newline as usual
  keydown(event) {
    if (event.key === "Enter" && !event.shiftKey) {
      event.preventDefault()
      // Use requestSubmit so the browser validates the form first
      this.formTarget.requestSubmit()
    }
  }

  scrollToBottom() {
    const el = this.messagesTarget
    el.scrollTop = el.scrollHeight
  }

  showTyping() {
    this.typingIndicatorTarget.classList.remove("hidden")
    this.typingIndicatorTarget.classList.add("flex")
    this.scrollToBottom()
  }

  hideTyping() {
    this.typingIndicatorTarget.classList.add("hidden")
    this.typingIndicatorTarget.classList.remove("flex")
  }

  disableForm() {
    if (this.hasSubmitBtnTarget) {
      this.submitBtnTarget.disabled = true
      this.submitBtnTarget.classList.add("opacity-50", "cursor-not-allowed")
    }
  }

  enableForm() {
    if (this.hasSubmitBtnTarget) {
      this.submitBtnTarget.disabled = false
      this.submitBtnTarget.classList.remove("opacity-50", "cursor-not-allowed")
    }
  }

  showError(message) {
    const errEl = document.getElementById("chat-errors")
    if (errEl) {
      errEl.innerHTML = `<div class="rounded-lg border border-rose-200 bg-rose-50 px-4 py-3 text-sm text-rose-800">${message}</div>`
    }
  }

  get csrfToken() {
    return document.querySelector("meta[name='csrf-token']")?.content ?? ""
  }
}
