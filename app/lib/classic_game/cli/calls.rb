# frozen_string_literal: true

module ClassicGame
  class Cli
    # view, act and propose: one call of Api each, answered in JSON. With
    # --save the game goes on from call to call, without it each starts anew.
    module Calls
      def cmd_view(args)
        file = need(args, 1, "view FILE [--save GAME] [--player ID] [--seed N]").first
        emit Api.view(load_game(file), player)
      end

      def cmd_act(args)
        file, *words = need(args, 2, "act FILE COMMAND [--save GAME] [--player ID] [--seed N]")
        answer Api.act(load_game(file), player, words.join(" "), latest_world: load_world(file))
        OK
      end

      def cmd_propose(args)
        file, change = need(args, 2, "propose FILE CHANGE [--save GAME] [--player ID] [--seed N]")
        events = answer(Api.propose(load_game(file), JSON.parse(change)))
        events.any? { |event| event["type"] == "refused" } ? PROBLEMS : OK
      end

      private

        def player
          options[:player] || "1"
        end

        def load_game(file)
          save = options[:save]
          game = State.new(load_world(save)) if save && File.exist?(save)
          game ||= State.start(load_world(file), seed: (options[:seed] || 1).to_i)
          game.player_state(player)
          game
        end

        def answer(result)
          File.write(options[:save], JSON.generate(result[:state].data)) if options[:save]
          emit result[:answer]
          result[:events]
        end
    end
  end
end
