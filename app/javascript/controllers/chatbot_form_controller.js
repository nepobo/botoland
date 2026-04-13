import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["provider", "model"]
  static values = { models: Object }

  connect() {
    // Populate models on page load if provider is selected
    this.updateModels()
  }

  updateModels() {
    const selectedProvider = this.providerTarget.value
    const models = this.modelsValue[selectedProvider] || []
    const currentModelValue = this.modelTarget.value

    // Clear existing options except the placeholder
    this.modelTarget.innerHTML = '<option value="">Select a model</option>'

    // Add new options
    models.forEach(model => {
      const option = document.createElement('option')
      option.value = model
      option.textContent = model
      this.modelTarget.appendChild(option)
    })

    // Restore the current model selection if it exists in the new list
    if (currentModelValue && models.includes(currentModelValue)) {
      this.modelTarget.value = currentModelValue
    }
  }
}
