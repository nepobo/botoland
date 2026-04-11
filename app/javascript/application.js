import "@hotwired/turbo-rails"

function scrollTestChatToBottom() {
  const messagesContainer = document.getElementById("chat-messages")

  if (messagesContainer) {
    messagesContainer.scrollTop = messagesContainer.scrollHeight
  }
}

document.addEventListener("turbo:load", () => {
  scrollTestChatToBottom()
})

document.addEventListener("turbo:before-stream-render", (event) => {
  const originalRender = event.detail.render

  event.detail.render = (streamElement) => {
    originalRender(streamElement)
    requestAnimationFrame(scrollTestChatToBottom)
  }
})
