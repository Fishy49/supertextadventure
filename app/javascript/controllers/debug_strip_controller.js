import { Controller } from "@hotwired/stimulus"
import { cable } from "@hotwired/turbo-rails"

// The footer's debug strip. The cable state is real. The CPU meter is a random
// walk with the occasional spike, because a terminal without a twitching load
// number is just a web page.
export default class extends Controller {
  static targets = ["cpu", "bar", "cable"]

  connect() {
    this.load = 6 + Math.random() * 10
    this.tick()
    this.timer = setInterval(() => this.tick(), 1400)
    this.checkCable()
    this.cableTimer = setInterval(() => this.checkCable(), 4000)
  }

  disconnect() {
    clearInterval(this.timer)
    clearInterval(this.cableTimer)
  }

  tick() {
    const spike = Math.random() < 0.06 ? 25 + Math.random() * 45 : 0
    let next = this.load + (Math.random() - 0.5) * 9 + spike
    if (spike === 0 && next > 35) next -= 7
    this.load = Math.min(98, Math.max(1, next))

    const percent = Math.round(this.load)
    if (this.hasCpuTarget) this.cpuTarget.textContent = `${String(percent).padStart(2, " ")}%`
    if (this.hasBarTarget) {
      const cells = Math.round(percent / 10)
      this.barTarget.textContent = "#".repeat(cells) + ".".repeat(10 - cells)
      this.barTarget.classList.toggle("is-hot", percent >= 70)
    }
  }

  async checkCable() {
    if (!this.hasCableTarget) return
    if (!document.querySelector("turbo-cable-stream-source")) {
      this.setCable("idle", "idle")
      return
    }
    try {
      const consumer = await cable.getConsumer()
      const open = consumer.connection.isOpen()
      this.setCable(open ? "ok" : "down", open ? "ok" : "down")
    } catch {
      this.setCable("?", "unknown")
    }
  }

  setCable(text, state) {
    this.cableTarget.textContent = `cable ${text}`
    this.cableTarget.dataset.state = state
  }
}
