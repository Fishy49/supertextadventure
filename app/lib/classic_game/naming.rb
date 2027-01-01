# frozen_string_literal: true

module ClassicGame
  # Decides which thing a player means, for items, people, creatures, exits and
  # topics alike. Compares whole words, so "key" finds the Rusty Key but
  # "monkey" and "ke" do not.
  module Naming
    module_function

    # The id of the thing the player means: by id, then by its exact name or
    # keyword, then by some words of its name, or words that share a keyword.
    def find(things, typed)
      typed = words(typed)
      return if typed.empty?

      things.keys.find { |id| words(id) == typed } ||
        things.keys.find { |id| [things[id]["name"], *things[id]["keywords"]].any? { |name| words(name) == typed } } ||
        things.keys.find { |id| (typed - words(things[id]["name"])).empty? || keyword?(things[id], typed) }
    end

    def keyword?(thing, typed)
      keywords = Array(thing["keywords"]).map { |keyword| words(keyword) } - [[]]
      keywords.any? { |keyword| (keyword - typed).empty? || (typed - keyword).empty? }
    end

    def words(text)
      text.to_s.downcase.scan(/[[:alnum:]'_-]+/)
    end
  end
end
