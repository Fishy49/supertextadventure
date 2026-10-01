# frozen_string_literal: true

# The landing page after login: pick up where you left off, or choose a door.
class HomeController < ApplicationController
  layout "tavern"

  def show
    @continue = current_user.games.recent_first.includes(:world, :host).limit(5)
    @worlds = World.visible_to(current_user).order(:name)
    @games_in_progress = current_user.games.classic.count
    open_tables = Game.chat.joinable_by_user(current_user)
    @open_tables = open_tables.recent_first.includes(:host).limit(3)
    @open_table_count = open_tables.count
  end
end
