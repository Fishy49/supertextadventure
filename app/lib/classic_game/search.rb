# frozen_string_literal: true

module ClassicGame
  # Finds out whether a game can be won, and whether a player can get stuck,
  # by playing it in every way that matters: each command that can change
  # something, and each way the dice can fall. What was seen before is not
  # played again. Dying is an end, not a dead end.
  #
  #   ClassicGame::Search.new(State.start(world, seed: 1)).report
  #   # => { "verdict" => "winnable", "win" => ["take key", ...], "dead_ends" => [], ... }
  class Search
    PLAYER = "1"
    LIMITS = { states: 20_000, depth: 200, seconds: 20 }.freeze

    # A game at one point. "from" has the points one command before it, and
    # "open" says that nobody played on from here.
    Node = Struct.new(:state, :strength, :parent, :command, :depth, :from, :open, keyword_init: true) do
      def commands
        parent ? [*parent.commands, command] : []
      end

      def won?
        state.data["won"]
      end
    end

    def initialize(state, player: PLAYER, **limits)
      @state = state
      @player = player
      @slice = Slice.new(state.world)
      @limits = LIMITS.merge(limits)
    end

    def report
      return { "verdict" => "no goal" } unless @state.world["goal"]

      started = now
      win = explore
      { "verdict" => verdict(win), "win" => win&.commands, "dead_ends" => win ? dead_ends : [],
        "states" => nodes.size, "seconds" => (now - started).round(2), "stopped_by" => @stopped_by }.compact
    end

    # False only if that is proven
    def winnable?
      explore(all: false).present? || @stopped_by.present?
    end

    private

      attr_reader :nodes

      def verdict(win)
        return "not proven" if @stopped_by

        win ? "winnable" : "not winnable"
      end

      # Breadth first, so the first win found is the shortest
      def explore(all: true)
        @nodes = []
        @alike = Hash.new { |seen, key| seen[key] = [] }
        @deadline = now + @limits[:seconds]
        visit(start)
        nodes.each do |node|
          next if node.won?
          next node.open = true if @stopped_by ||= limit(node)

          play_on(node)
          break if @win && !all
        end
        @win
      end

      def limit(node)
        return "states" if nodes.size >= @limits[:states]
        return "depth" if node.depth >= @limits[:depth]

        "seconds" if now > @deadline
      end

      def play_on(node)
        Moves.new(state: node.state, player_id: PLAYER, fights: @slice.fights?).to_a.each do |command|
          node.state.outcomes(PLAYER, command).each do |state|
            visit(settle(state), node, command) unless state.dead?(PLAYER)
          end
        end
      end

      # A game that is like one seen before, and no better, has nothing to add
      def visit(state, parent = nil, command = nil)
        alike = @alike[everything_but_strength(state)]
        strength = strength(state)
        node = alike.find { |known| known.strength.zip(strength).all? { |its, mine| its >= mine } }
        unless node
          node = Node.new(state: state, strength: strength, parent: parent, command: command, from: [],
                          depth: parent ? parent.depth + 1 : 0)
          [alike, nodes].each { |list| list << node }
          @win ||= node if node.won?
        end
        node.from << [parent, command] if parent
      end

      # More health is never worse. Nor is a weaker creature, or one that has waited less.
      def strength(state)
        player = state.player_state(PLAYER)
        against = [state.data["creature_health"], *player.values_at("room_actions", "room_entries")]
        [player["health"], *against.flat_map { |counts| counts.sort.map { |_, count| -count } }]
      end

      def everything_but_strength(state)
        player = state.player_state(PLAYER).except("health", "room_actions", "room_entries")
        state.data.except("world_snapshot", "creature_health").merge("player_states" => player)
      end

      # One player starts, with what all of them carry
      def start
        state = LoadedDice.new(@state.copy.data.merge("world_snapshot" => @slice.world))
        player = state.player_state(@player)
        player["inventory"] = state.data["player_states"].values.flat_map { |one| one["inventory"] }
        state.data["player_states"] = { PLAYER => player.except("confirming_restart") }
        fill_in(state)
        forget(state)
        settle(state)
      end

      # What the engine only writes down once it is needed
      def fill_in(state)
        state.world["rooms"].each_key { |id| state.room_state(id) }
        containers = (state.world["items"] || {}).select { |_, item| item["is_container"] }.keys
        containers.each do |id|
          state.contents(id)
          state.container_open?(id) ? state.open_container(id) : state.close_container(id)
        end
        (state.world["creatures"] || {}).each_key { |id| state.creature_health(id) } if @slice.fights?
      end

      # What the slice left out
      def forget(state)
        left = state.world.values_at("items", "npcs", "creatures").compact.flat_map(&:keys)
        lists(state).each { |ids| ids.select! { |id| left.include?(id) } }
        state.data["npc_movement"].slice!(*left)
        state.data["creature_health"].slice!(*(left if @slice.fights?))
      end

      # Two games with the same future must look the same
      def settle(state)
        state.data["turn_count"] = 0
        lists(state).each(&:sort!)
        state.data["npc_movement"].each do |id, progress|
          turns = progress["turns_in_step"]
          progress["turns_in_step"] = [turns, @slice.longest_stop(id)].min if turns
        end
        player = state.player_state(PLAYER)
        player["visited_rooms"] = []
        player["health"] = player["max_health"] unless @slice.fights?
        @slice.counts.each do |count, caps|
          player[count] = caps.to_h { |room, cap| [room, [player.dig(count, room) || 0, cap].min] }
        end
        state
      end

      def lists(state)
        rooms, containers = state.data.values_at("room_states", "container_states").map(&:values)
        [state.player_state(PLAYER)["inventory"], *rooms.flat_map(&:values), *containers.pluck("contents").compact]
      end

      # For each command that turns a game that can be won into one that
      # cannot, in each room, the shortest way to do it
      def dead_ends
        winnable = Set.new.compare_by_identity
        queue = nodes.select { |node| node.won? || node.open }
        while (node = queue.pop)
          queue.concat(node.from.map(&:first)) if winnable.add?(node)
        end
        ways = nodes.reject { |one| winnable.include?(one) }.flat_map(&:from)
        ways.select! { |before, _| winnable.include?(before) }
        ways.uniq { |before, command| [before.state.player_state(PLAYER)["current_room"], command] }
            .map { |before, command| [*before.commands, command] }
      end

      def now
        Process.clock_gettime(Process::CLOCK_MONOTONIC)
      end
  end
end
