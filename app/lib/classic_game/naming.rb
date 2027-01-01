# frozen_string_literal: true

module ClassicGame
  # Decides whether what the player typed is a name for a thing. Compares
  # whole words, so "key" finds the Rusty Key but "monkey" and "ke" do not.
  module Naming
    module_function

    def called?(thing, typed)
      typed = words(typed)
      return false if typed.empty?

      keywords = Array(thing["keywords"]).map { |keyword| words(keyword) }.reject(&:empty?)
      (typed - words(thing["name"])).empty? ||
        keywords.any? { |keyword| (keyword - typed).empty? || (typed - keyword).empty? }
    end

    def words(text)
      text.to_s.downcase.scan(/[[:alnum:]'_-]+/)
    end
  end
end
