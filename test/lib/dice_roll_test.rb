# frozen_string_literal: true

require "test_helper"

class DiceRollTest < ActiveSupport::TestCase
  test "any size of die rolls between one and its size" do
    [4, 7, 20, 100].each do |sides|
      rolls = Array.new(300) { DiceRoll.new("1d#{sides}").total }

      assert_empty rolls - (1..sides).to_a, "1d#{sides}"
      assert_operator rolls.max, :>, sides / 2, "1d#{sides}"
    end
  end

  test "several dice and a modifier add up" do
    roll = DiceRoll.new("3d100-2")

    assert_equal 3, roll.result_dice.size
    assert_equal roll.result_dice.sum(&:first) - 2, roll.total
  end

  test "a die without sides rolls nothing" do
    assert_equal 0, DiceRoll.new("1d0").total
  end
end
