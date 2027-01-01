# frozen_string_literal: true

class Message < ApplicationRecord
  belongs_to :game
  belongs_to :game_user, optional: true

  serialize :event_data

  # The database cannot store a NUL character
  normalizes :content, with: ->(content) { content.delete("\u0000") }

  scope :latest, -> { order(id: :desc) }
  scope :oldest, -> { order(id: :asc) }
  scope :for_game, ->(game) { where(game_id: game.id, is_system_message: false).latest }
  scope :visible_to, ->(user) { where("visible_to_user_ids IS NULL OR ? = ANY(visible_to_user_ids)", user.id) }
  before_create :parse_dice_rolls
  before_create -> { self.pending = true }, if: proc { game.classic? && player_message? }

  after_create_commit -> { streams.each { |s| broadcast_append_to(*s) } }, unless: proc { is_system_message? }
  after_update_commit -> { streams.each { |s| broadcast_replace_to(*s) } }, unless: proc { is_system_message? }
  after_create_commit :set_user_active_at, unless: proc { is_system_message? }
  after_create_commit :enqueue_classic_command, if: :pending?

  def event?
    event_type.present?
  end

  def host_message?
    game_user.nil?
  end

  def player_message?
    !event? && !host_message? && !is_system_message?
  end

  def display_name
    return sender_name if sender_name.present?

    game_user&.character_name || game.host_display_name
  end

  private

    # The whole game listens to [game, :messages], each player also to their own.
    def streams
      return [[game, :messages]] if visible_to_user_ids.nil?

      visible_to_user_ids.map { |user_id| [game, :messages, user_id] }
    end

    def parse_dice_rolls
      return unless content&.downcase&.starts_with?("/roll ")

      self.event_type = "roll"

      arguments = content.downcase.delete("/roll")

      self.event_data = DiceRoll.new(arguments)
    end

    def set_user_active_at
      game_user.update(active_at: DateTime.now) unless host_message?
    end

    def enqueue_classic_command
      ClassicCommandJob.perform_later(id)
    end
end
