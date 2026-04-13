import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["tab", "panel"]

  connect() {
    this.activate("overview")
  }

  show(event) {
    const tabName = event.currentTarget.dataset.tabName
    this.activate(tabName)
  }

  activate(tabName) {
    this.tabTargets.forEach((tab) => {
      const active = tab.dataset.tabName === tabName
      tab.classList.toggle("border-indigo-500", active)
      tab.classList.toggle("text-indigo-600", active)
      tab.classList.toggle("border-transparent", !active)
      tab.classList.toggle("text-gray-600", !active)
    })

    this.panelTargets.forEach((panel) => {
      const active = panel.dataset.tabPanel === tabName
      panel.classList.toggle("hidden", !active)
    })
  }
}
