import { Controller } from "@hotwired/stimulus"

// A form in short steps. One step shows at a time; the tabs above mark where
// you are. Nothing is submitted until the last step's button.
export default class extends Controller {
  static targets = ["step", "tab"]

  connect() {
    this.index = 0
    this.render()
  }

  next() {
    this.index = Math.min(this.stepTargets.length - 1, this.index + 1)
    this.render()
    this.focusFirstField()
  }

  back() {
    this.index = Math.max(0, this.index - 1)
    this.render()
  }

  render() {
    this.stepTargets.forEach((step, i) => step.classList.toggle("hidden", i !== this.index))
    this.tabTargets.forEach((tab, i) => {
      tab.classList.toggle("is-on", i === this.index)
      tab.classList.toggle("is-done", i < this.index)
    })
  }

  focusFirstField() {
    const field = this.stepTargets[this.index].querySelector("input:not([type='hidden']):not([type='radio']), select, textarea")
    if (field) field.focus()
  }
}
