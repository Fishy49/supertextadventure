import { Controller } from "@hotwired/stimulus"

// The new-game card in a world: Solo or With friends. Choosing friends reveals
// the seats and who-can-join choices.
export default class extends Controller {
  static targets = ["mode", "friends"]

  connect() {
    this.toggle()
  }

  toggle() {
    const friends = this.modeTargets.some((radio) => radio.checked && radio.value === "friends")
    this.friendsTargets.forEach((element) => element.classList.toggle("hidden", !friends))
  }
}
