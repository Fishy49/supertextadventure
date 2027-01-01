# frozen_string_literal: true

class Game < ApplicationRecord
  belongs_to :host, class_name: "User",
                    foreign_key: :created_by,
                    primary_key: :id,
                    inverse_of: :hosted_games,
                    optional: true

  has_many :game_users, inverse_of: :game, dependent: :destroy
  has_many :users, through: :game_users

  has_many :messages, inverse_of: :game, dependent: :destroy

  belongs_to :world, optional: true

  enum :game_type, {
    chat: "chat",
    classic: "classic"
  }, default: "chat"

  scope :joinable_by_user, ->(user) { where(status: :open).where.not(created_by: user.id) }

  before_create :set_uuid

  after_save :broadcast_context, if: :saved_change_to_current_context?
  after_save :dump_game_state_to_file, if: :should_dump_game_state?

  after_create_commit :setup_classic_game, if: :classic?

  validates :created_by, presence: true
  validates :name, uniqueness: true, allow_nil: true
  validates :starting_hp, numericality: { greater_than: 0 }, allow_nil: true, on: :create

  attr_accessor :skip_game_state_dump

  def game_user(user)
    game_users.find_by(user_id: user.id)
  end

  def host?(user)
    created_by == user&.id
  end

  def user_in_game?(user)
    game_users.pluck(:user_id).include?(user.id)
  end

  def can_user_join?(user)
    !user_in_game?(user) && !host?(user) && !max_players?
  end

  def max_players?
    max_players.present? && game_users.count >= max_players
  end

  def broadcast_updated_player_list
    broadcast_replace_to(self, :players, target: :players, partial: "/games/players",
                                         locals: { game_users: game_users.joined, for_host: false })
  end

  # A restart clears the log, but not the lines still waiting to be played.
  def clear_log
    messages.where(pending: false).destroy_all
  end

  # A copy with everyone who joined. Nothing is saved until it is written back to game_state.
  def state
    state = ClassicGame::State.new(game_state.dup).copy
    state.seat(game_users.pluck(:user_id, :character_name))
    state
  end

  private

    def set_uuid
      self.uuid = SecureRandom.uuid
    end

    def broadcast_context
      broadcast_replace_to(self, :state, target: :context_content, partial: "/games/current_context",
                                         locals: { game: self })
    end

    def setup_classic_game
      # Use the selected world, or fall back to the first available
      selected_world = world || World.first

      raise "No worlds available! Please create a world first." unless selected_world

      errors = ClassicGame::WorldValidator.new(selected_world.world_data).messages
      raise "Invalid world data: #{errors.join('; ')}" if errors.any?

      state = ClassicGame::State.start(selected_world.world_data, seed: Random.rand(2**53),
                                                                  starting_hp: starting_hp || 10)
      opening = ClassicGame::Engine.opening(state)
      update!(world: selected_world, game_state: state.data)
      seat_host
      messages.create!(content: ClassicGame::Narrator.story([opening], nil)) # no game_user, so it reads as the narrator
    end

    # The engine narrates a classic game, so whoever starts one is a player in it.
    def seat_host
      game_users.create!(user: host, character_name: host.username)
    end

    def should_dump_game_state?
      ENV["ENABLE_WORLD_SYNC"] == "true" &&
        !skip_game_state_dump &&
        saved_change_to_game_state? &&
        classic?
    end

    def dump_game_state_to_file
      sync_dir = Rails.root.join("tmp/games")
      FileUtils.mkdir_p(sync_dir)

      file_path = sync_dir.join("#{id}.json")

      # Read old content if file exists
      old_data = nil
      if File.exist?(file_path)
        begin
          old_data = JSON.parse(File.read(file_path))
        rescue JSON::ParserError
          # Ignore parse errors for old file
        end
      end

      # Write new content
      File.write(file_path, JSON.pretty_generate(game_state))

      # Show diff if old data existed
      if old_data
        changes = JsonDiff.diff(old_data, game_state)
        if changes.any?
          SYNC_LOGGER.info ""
          SYNC_LOGGER.info "Game ##{id} (#{name}) state changed:"
          SYNC_LOGGER.info JsonDiff.format_changes(changes, game_state)
          SYNC_LOGGER.info ""
        end
      else
        SYNC_LOGGER.info "Dumped Game ##{id} (#{name}) state to #{file_path}"
      end
    rescue StandardError => e
      SYNC_LOGGER.error "Failed to dump Game ##{id}: #{e.message}"
    end
end
