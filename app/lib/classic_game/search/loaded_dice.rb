# frozen_string_literal: true

module ClassicGame
  class Search
    # A state whose dice fall as told, so that every way they can fall is played
    class LoadedDice < State
      attr_writer :falls, :rolls

      # The states after a command, one for each way the dice can fall
      def outcomes(player_id, command)
        ways = [[]]
        states = []
        while (@falls = ways.pop)
          @rolls = []
          states << Engine.execute(state: self, player_id: player_id, command_text: command)[:state]
          (@falls.size...@rolls.size).each { |roll| ways << [*@falls, *Array.new(roll - @falls.size, 0), 1] }
        end
        states
      end

      def copy
        super.tap do |twin|
          twin.falls = @falls
          twin.rolls = @rolls
        end
      end

      # Every roll is won or lost, so the lowest and the highest are enough
      def rand(range)
        @rolls << range
        range.minmax[@falls[@rolls.size - 1] || 0]
      end
    end
  end
end
