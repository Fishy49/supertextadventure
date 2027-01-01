# frozen_string_literal: true

class Game < ApplicationRecord
  include ClassicGame::Containers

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

  # Classic game state methods
  def world_snapshot
    game_state["world_snapshot"] || {}
  end

  def player_state(user_id)
    game_state.dig("player_states", user_id.to_s) || initialize_player_state(user_id)
  end

  def update_player_state(user_id, new_state)
    self.game_state ||= {}
    game_state["player_states"] ||= {}
    game_state["player_states"][user_id.to_s] = new_state
    save!
  end

  def room_state(room_id)
    game_state.dig("room_states", room_id.to_s) || initialize_room_state(room_id)
  end

  def update_room_state(room_id, new_state)
    self.game_state ||= {}
    game_state["room_states"] ||= {}
    game_state["room_states"][room_id.to_s] = new_state
    save!
  end

  def get_flag(flag_name)
    game_state.dig("global_flags", flag_name.to_s)
  end

  def set_flag(flag_name, value)
    self.game_state ||= {}
    game_state["global_flags"] ||= {}
    game_state["global_flags"][flag_name.to_s] = value
    save!
  end

  def unlock_exit(room_id, direction, once: false)
    self.game_state ||= {}
    game_state["unlocked_exits"] ||= {}
    exit_key = "#{room_id}_#{direction}"
    game_state["unlocked_exits"][exit_key] = once ? "once" : true
    save!
  end

  # An exit unlocked for one passage locks again behind the player
  def relock_exit(room_id, direction)
    game_state["unlocked_exits"].delete_if { |key, value| key == "#{room_id}_#{direction}" && value == "once" }
    save!
  end

  def exit_unlocked?(room_id, direction)
    exit_key = "#{room_id}_#{direction}"
    game_state.dig("unlocked_exits", exit_key) || false
  end

  def reveal_exit(room_id, direction)
    self.game_state ||= {}
    game_state["revealed_exits"] ||= {}
    exit_key = "#{room_id}_#{direction}"
    game_state["revealed_exits"][exit_key] = true
    save!
  end

  def exit_revealed?(room_id, direction)
    exit_key = "#{room_id}_#{direction}"
    game_state.dig("revealed_exits", exit_key) || false
  end

  def turn_count
    game_state["turn_count"] || 0
  end

  def increment_turn_count
    self.game_state ||= {}
    game_state["turn_count"] = turn_count + 1
    save!
    game_state["turn_count"]
  end

  def npc_movement_state(entity_id)
    game_state.dig("npc_movement", entity_id.to_s) || {}
  end

  def update_npc_movement_state(entity_id, state)
    self.game_state ||= {}
    game_state["npc_movement"] ||= {}
    game_state["npc_movement"][entity_id.to_s] = state
    save!
  end

  private

    def initialize_player_state(_user_id)
      starting_room = world_snapshot.dig("meta", "starting_room") || world_snapshot["rooms"]&.keys&.first

      {
        "current_room" => starting_room,
        "inventory" => [],
        "health" => starting_hp || 10,
        "max_health" => starting_hp || 10,
        "visited_rooms" => [starting_room],
        "flags" => {}
      }
    end

    def initialize_room_state(room_id)
      room_def = world_snapshot.dig("rooms", room_id.to_s)
      return {} unless room_def

      {
        "items" => room_def["items"] || [],
        "npcs" => ClassicGame::NpcMovementProcessor.starting_in(world_snapshot, room_id, "npcs"),
        "creatures" => ClassicGame::NpcMovementProcessor.starting_in(world_snapshot, room_id, "creatures"),
        "modified" => false
      }
    end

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

      # Update game to use this world if not already set
      update!(world: selected_world) unless world

      # Snapshot the world data into game_state to isolate from future world changes
      world_snapshot_data = selected_world.world_data.deep_dup

      # Validate dice roll directives have both branches
      validation_errors = ClassicGame::Engine.validate_world_data(world_snapshot_data)
      raise "Invalid world data: #{validation_errors.join('; ')}" if validation_errors.any?

      update!(game_state: {
                "world_snapshot" => world_snapshot_data,
                "player_states" => {},
                "room_states" => {},
                "global_flags" => {},
                "container_states" => {},
                "turn_count" => 0,
                "npc_movement" => {}
              })
      seat_host

      # Generate starting room description
      starting_room_description = generate_starting_room_description

      # Send initial room description (as a host message so it broadcasts)
      Message.create!(
        game: self,
        content: starting_room_description
        # NOTE: no game_user_id, so it's a "host" message that will broadcast
      )
    end

    # The engine narrates a classic game, so whoever starts one is a player in it.
    def seat_host
      game_users.create!(user: host, character_name: host.username)
    end

    def generate_starting_room_description
      ClassicGame::StartingRoom.describe(self)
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
