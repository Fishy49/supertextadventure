# frozen_string_literal: true

class DiceRoll
  # The sizes app/views/ascii has a drawing for
  DRAWN_DICE = %w[4 6 8 10 12 20 100].freeze
  attr_accessor :result_dice, :modifiers

  def initialize(argument_string, random: Random)
    arguments = argument_string.scan(/\b(\d{1,2}d\d{1,3})\b|([-+]\d{1,2})/)
    dice_strings = arguments.filter_map(&:first)
    modifiers = arguments.filter_map(&:last)

    @modifiers = modifiers.presence || []
    @result_dice = roll_dice(dice_strings, random)
  end

  # Dice that have been rolled already
  def self.of(dice, modifiers)
    new("").tap do |roll|
      roll.result_dice = dice
      roll.modifiers = modifiers
    end
  end

  def roll_dice(dice_strings, random)
    rolls = []

    dice_strings.each do |dice_string|
      next unless dice_string.include?("d")

      count, die = dice_string.split("d")
      next if die.to_i.zero?

      rolls << [count, die]
    end

    results = []
    rolls.each do |roll|
      roll.first.to_i.times do
        results << [random.rand(1..roll.last.to_i), roll.last]
      end
    end

    results
  end

  def modifiers_total
    return 0 if @modifiers.nil?

    @modifiers.sum(&:to_i)
  end

  def total
    dice_total = @result_dice.sum(&:first)
    dice_total + modifiers_total
  end
end
