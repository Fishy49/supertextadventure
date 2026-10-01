import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["tab", "panel"]
  static values = { active: { type: String, default: "inventory" } }

  connect(){
    this.render()
  }

  switch({ params }){
    if(!params.name){ return }
    this.activeValue = params.name
  }

  activeValueChanged(){
    this.render()
  }

  // Move to the previous or next tab; used by the [ and ] keys.
  step(direction){
    const names = this.tabTargets.map((tab) => tab.dataset.sidebarTabsNameParam)
    if(names.length === 0){ return }
    const index = names.indexOf(this.activeValue)
    const next = (index + direction + names.length) % names.length
    this.activeValue = names[next]
  }

  render(){
    this.tabTargets.forEach((tab) => {
      const active = tab.dataset.sidebarTabsNameParam === this.activeValue
      tab.classList.toggle("is-active", active)
      tab.setAttribute("aria-selected", active.toString())
    })

    this.panelTargets.forEach((panel) => {
      const active = panel.dataset.sidebarTabsName === this.activeValue
      panel.classList.toggle("hidden", !active)
    })
  }
}
