# frozen_string_literal: true

module WorldsHelper
  # JSON for a <script type="application/json"> tag: escapes anything that could close the tag.
  def builder_json(data)
    ERB::Util.json_escape(data.to_json).html_safe # rubocop:disable Rails/OutputSafety
  end

  # "4 rooms, 9 items, 1 character, 1 creature. By rick."
  def world_facts(world)
    counts = [
      pluralize(world.rooms.size, "room"),
      pluralize(world.items.size, "item"),
      pluralize(world.npcs.size, "character"),
      pluralize(world.creatures.size, "creature")
    ]
    "#{counts.join(', ')}. By #{world_author_name(world)}."
  end

  def world_author_name(world)
    world.author&.username || world.data.dig("meta", "author").presence || "the house"
  end
end
