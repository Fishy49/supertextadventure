import { Controller } from "@hotwired/stimulus"
import { get, post, patch } from '@rails/request.js'

export default class extends Controller {
  static targets = [ "error" ]
  static outlets = [ "game-user" ]
  static values = {
    id: Number,
    userId: String,
    gameType: String
  }

  observer = null
  scrollPosition = 'last'
  message_count = 0

  connect(){
    const targetNode = document.querySelector('.grid-in-message-container');
    let game_messages = targetNode.querySelectorAll('.game-message')

    this.message_count = game_messages.length
    if(this.message_count > 0) {
      targetNode.scrollTo(0, targetNode.scrollHeight)
    }

    setTimeout(() => {      
      document.getElementById('loading-modal').remove();
      document.getElementById('message-content-wrapper').classList.remove('invisible');
    }, 500)

    // If messages are being loaded from scrolling "up", we want the
    // mutation observer to scroll the view to 0, otherwise all the way down
    document.addEventListener('turbo:before-stream-render', (event) => {
      if(event.detail.newStream.target == 'messages' || event.detail.newStream.target.indexOf("message_") === 0) {
        if(event.detail.newStream.action == 'prepend') {
          this.scrollPosition = document.getElementById('game-messages').getBoundingClientRect().height
        } else {
          this.scrollPosition = 'last'
          this.clear_client_messages()
        }
      }
    });

    // Follow new text when the reader is at the bottom or just sent a
    // command. Otherwise leave them where they are and offer a way down.
    this.atBottom = true
    this.forceScroll = false
    targetNode.addEventListener('scroll', () => {
      this.atBottom = targetNode.scrollHeight - targetNode.scrollTop - targetNode.clientHeight < 48
      if(this.atBottom){
        this.hide_new_below()
      } else {
        this.forceScroll = false
      }
    })

    const callback = (mutationsList) => {
      for(const mutation of mutationsList) {
        if(mutation.type !== 'childList'){ continue }

        const count = targetNode.querySelectorAll('.game-message').length
        const grew = count != this.message_count
        this.message_count = count

        if(this.scrollPosition != 'last'){ continue }

        if(this.forceScroll || this.atBottom){
          targetNode.scrollTo(0, targetNode.scrollHeight)
        } else if(grew) {
          this.show_new_below()
        }
      }
    }

    this.observer = new MutationObserver(callback)
    this.observer.observe(targetNode, { attributes: true, childList: true, subtree: true })
  }

  disconnect(){
    this.observer.disconnect()
  }

  is_host(){
    return this.userIdValue == "host"
  }

  capture_input(e) {
    if(e.keyCode != 13){ return }

    e.preventDefault()
    this.send_command(e.target.textContent.trim())
  }

  // Runs a command as if it had been typed: the prompt clears (remembering
  // the text for the up arrow), client hints go away, and the text posts as
  // a message. Clicked words in the transcript come through here too.
  send_command(inputText){
    if(inputText === ""){ return false }

    if(!this.is_host() && this.muted()){
      this.show_error("You are muted!", true)
      return false
    }

    const terminal = window.stimulus_controller("terminalInput", "terminal")
    terminal.set_input(inputText)

    if(this.gameTypeValue === "classic" && ["i", "inv", "inventory"].includes(inputText.toLowerCase())){
      terminal.clear_input()
      this.show_client_message("Thine inventory is innith thine sidebar!")
      return false
    }

    this.clear_client_messages()
    terminal.clear_input()
    terminal.refocus()
    this.forceScroll = true
    this.errorTarget.style.display = "none"

    let game_payload = {
      message: {
        game_id: this.idValue,
        game_user_id: this.userIdValue,
        content: inputText
      }
    }
    post("/messages", { body: game_payload, responseKind: "turbo-stream" })
    return true
  }

  muted(){
    return this.gameUserOutlets.some((player) => {
      return player.idValue.toString() == this.userIdValue && player.mutedValue == true
    })
  }

  show_error(text, fade){
    window.stimulus_controller("terminalInput", "terminal").show_error(text, fade)
  }

  show_client_message(text){
    const messages = document.getElementById("game-messages")
    if(!messages){ return }

    this.clear_client_messages()

    const div = document.createElement("div")
    div.className = "game-message client-message transition-opacity duration-500"
    div.dataset.clientMessage = "true"
    div.textContent = text
    messages.appendChild(div)

    const container = document.querySelector(".grid-in-message-container")
    if(container){ container.scrollTo(0, container.scrollHeight) }

    setTimeout(() => {
      if(!div.isConnected){ return }
      div.classList.add("opacity-0")
      setTimeout(() => div.remove(), 500)
    }, 4000)
  }

  show_new_below(){
    document.getElementById("new-below")?.classList.remove("hidden")
  }

  hide_new_below(){
    document.getElementById("new-below")?.classList.add("hidden")
  }

  clear_client_messages(){
    document.querySelectorAll("[data-client-message='true']").forEach((el) => el.remove())
  }
}
