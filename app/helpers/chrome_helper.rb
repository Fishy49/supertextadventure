# frozen_string_literal: true

# The terminal chrome: the shell-path breadcrumb in the header, key caps for
# hotkeys, and the numbers on the footer's debug strip.
module ChromeHelper
  HOME = "~"

  # The header breadcrumb as a shell path. Returns [[label, url], ...]; the
  # last entry is the current directory and is drawn without a link. The
  # record is whatever the page is about: a game, a world, or a user.
  def shell_path(record: nil)
    [[HOME, logged_in? ? home_path : root_path]] + shell_path_crumbs(record)
  end

  def shell_path_crumbs(record)
    case controller_path
    when "home" then []
    when "games" then game_crumbs(record)
    when "worlds" then world_crumbs(record)
    when "worlds/games" then world_crumbs(record&.world) + [["new-game", nil]]
    when "users" then user_crumbs(record)
    when "setup_tokens" then [["invites", setup_tokens_path]]
    else request.path.split("/").compact_blank.map { |segment| [segment, nil] }
    end
  end

  def shell_slug(name)
    name.to_s.parameterize.presence || "untitled"
  end

  # A key cap that appears once keyboard mode is on (the first Tab press).
  def key_cap(key)
    tag.kbd(key, class: "key", aria: { hidden: true })
  end

  # A key cap that is always visible, for legends and the keys overlay.
  def kbd(key)
    tag.kbd(key, class: "kbd")
  end

  def request_elapsed_ms
    started = request.env["supertextadventure.started_at"]
    return nil unless started

    ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round
  end

  # Rails moves the controller's SQL time into the controller before the view
  # renders, so the total is that plus whatever the view has run so far.
  def request_db_stats
    stats = ActiveRecord::RuntimeRegistry.stats
    before_render = controller.instance_variable_get(:@_db_runtime).to_f
    { ms: (before_render + stats.sql_runtime).round(1), count: stats.queries_count }
  end

  # "user#1 game#42": the ids of the signed-in user and the page's records.
  def debug_record_ids(*records)
    ids = []
    ids << "user##{current_user.id}" if logged_in?
    records.compact.select(&:persisted?).each do |record|
      ids << "#{record.model_name.singular}##{record.id}"
    end
    ids
  end

  private

    # A table lives under the tavern; a classic game lives under its world.
    def game_crumbs(game)
      return [["tavern", tavern_path], ["new", nil]] if %w[new create].include?(action_name)
      return [["tavern", tavern_path]] unless game&.persisted?

      crumbs = if game.classic? && game.world
                 [["worlds", worlds_path], [shell_slug(game.world.name), world_path(game.world)]]
               else
                 [["tavern", tavern_path]]
               end
      crumbs << [shell_slug(game.name), game_path(id: game.uuid)]
      crumbs << [action_name, nil] if %w[edit update lobby].include?(action_name)
      crumbs
    end

    def world_crumbs(world)
      crumbs = [["worlds", worlds_path]]
      if %w[new create].include?(action_name) && controller_path == "worlds"
        crumbs << ["new", nil]
      elsif world&.persisted?
        crumbs << [shell_slug(world.name), world_path(world)]
        crumbs << [action_name, nil] if %w[edit update].include?(action_name) && controller_path == "worlds"
      end
      crumbs
    end

    def user_crumbs(user)
      crumbs = [["users", users_path]]
      if %w[new create].include?(action_name)
        crumbs << ["new", nil]
      elsif user&.persisted?
        crumbs << [shell_slug(user.username), user_path(user)]
        crumbs << [action_name, nil] if %w[edit update].include?(action_name)
      end
      crumbs
    end
end
