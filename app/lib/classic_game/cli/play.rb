# frozen_string_literal: true

module ClassicGame
  class Cli
    # play: run a world through the engine with no database. Input comes
    # from --script, --commands, a piped stdin, or an interactive prompt.
    module Play
      QUIT = %w[quit q].freeze

      def cmd_play(args)
        file = need(args, 1, "play FILE [--script FILE | --commands \"a; b\"] [--seed N] [--json]").first
        world = load_world(file)
        script = script_text
        return interactive(world) if script.nil?

        seed = (options[:seed] || 1).to_i
        result = Walkthrough.run(world, script, seed: seed)
        json? ? emit_result(result) : print_result(world, result)
        result.ok? ? OK : PROBLEMS
      end

      private

        def script_text
          return File.read(options[:script]) if options[:script]
          return options[:commands].split(";").map(&:strip).reject(&:empty?).join("\n") if options[:commands]
          return input.read unless input.respond_to?(:tty?) && input.tty?

          nil
        end

        def interactive(world)
          play = Playthrough.new(world, seed: options[:seed]&.to_i)
          out.puts play.intro
          loop do
            out.print "\n> "
            out.flush
            line = input.gets
            break if line.nil?

            command = line.strip
            next if command.empty?
            break if QUIT.include?(command.downcase)

            out.puts play.run(command).response
          end
          out.puts
          print_view(play.view)
          OK
        end

        def print_result(world, result)
          out.puts Playthrough.new(world).intro
          result.steps.each do |step|
            if step.kind == :command
              out.puts "\n> #{step.command}"
              out.puts step.response
            else
              mark = step.ok ? "ok  " : "FAIL"
              out.puts "\n[#{mark}] line #{step.line}: #{step.text}#{"  (#{step.detail})" unless step.ok}"
            end
          end
          out.puts
          print_view(result.view)
          failures = result.failures
          passed = result.expectations.size - failures.size
          out.puts "seed #{result.seed}: #{passed} of #{result.expectations.size} expectations passed"
        end

        def print_view(view)
          out.puts "--- state ---"
          out.puts "room: #{view['room']['id']}"
          out.puts "inventory: #{view['inventory'].pluck('id').join(', ').presence || '(empty)'}"
          out.puts "health: #{view['health']}/#{view['max_health']}"
          flags = view["flags"].select { |_, v| v }.keys
          out.puts "flags: #{flags.join(', ').presence || '(none)'}"
          out.puts "turns: #{view['turns']}"
          doing = { "fighting" => "in combat", "rolling" => "dice roll pending", "dead" => "dead" }[view["status"]]
          out.puts doing if doing
          out.puts "goal reached" if view["won"]
        end

        def emit_result(result)
          emit({
                 "ok" => result.ok?, "seed" => result.seed,
                 "steps" => result.steps.map do |s|
                   s.to_h.except(:kind).merge("kind" => s.kind.to_s).compact.transform_keys(&:to_s)
                 end,
                 "view" => result.view
               })
        end
    end
  end
end
