# frozen_string_literal: true

class GameUser < ApplicationRecord
  belongs_to :game, inverse_of: :game_users
  belongs_to :user, inverse_of: :game_users
  has_many :messages, inverse_of: :game_user, dependent: :nullify
  # has_many :inventory, class_name: "InventoryItem", inverse_of: :game_user, dependent: :destroy

  validates :character_name, presence: true, on: :create

  scope :joined, -> { order(id: :asc) }

  before_create :check_game_users_count
  before_create :set_starting_health

  after_create_commit :broadcast_new_player

  after_update_commit :create_health_change_event_message, if: :saved_change_to_current_health?
  after_update_commit :broadcast_row, if: lambda {
    saved_change_to_current_health? || saved_change_to_can_message? || saved_change_to_active_at?
  }

  # What is shown of this player. A classic game knows it, a chat game keeps health here.
  def view
    return { "health" => current_health, "max_health" => max_health } unless game.classic?

    ClassicGame::View.of(game.state, user_id)
  end

  # The row in the list of players is for everyone, the inventory only for its owner.
  def broadcast_sidebar
    broadcast_row
    broadcast_replace_to(game, :messages, user_id, target: "player_inventory_#{user_id}", partial: "/games/inventory",
                                                   locals: { game_user: self })
  end

  private

    def check_game_users_count
      return unless game.max_players?

      errors.add(:base, "Game is full.")
      raise ActiveRecord::RecordInvalid, self
    end

    def set_starting_health
      return unless game.enable_hp?

      self.max_health = game.starting_hp
      self.current_health = game.starting_hp
    end

    def broadcast_new_player
      broadcast_replace_to(game, :players, target: :players, partial: "/games/players",
                                           locals: { game_users: game.game_users.joined, for_host: false })
      broadcast_replace_to(game, :host_players, target: :players, partial: "/games/players",
                                                locals: { game_users: game.game_users.joined, for_host: true })
    end

    def create_health_change_event_message
      game.messages.create(
        event_type: "health_change",
        event_data: { "game_user_id" => id, "previous_health" => current_health_before_last_save,
                      "current_health" => current_health }
      )
    end

    def broadcast_row
      broadcast_replace_to(game, :players, target: "game_user_#{id}", partial: "/games/player",
                                           locals: { game_user: self, for_host: false })
      broadcast_replace_to(game, :host_players, target: "game_user_#{id}", partial: "/games/player",
                                                locals: { game_user: self, for_host: true })
    end
end
