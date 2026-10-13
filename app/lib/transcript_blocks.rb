# frozen_string_literal: true

# Reads the engine's plain-text output and sorts each piece into a role, so
# the transcript can set a room name as a title, a guard's line as speech,
# and an exit as something you can click. The engine keeps speaking plain
# text for the CLI and the walkthroughs; this is the one place that knows
# its conventions. Anything it does not recognize is narration.
module TranscriptBlocks
  Block = Struct.new(:role, :text, :label, :names, :commands, :speaker, :quote, keyword_init: true)

  TITLE = /\A=== (.+) ===\z/
  EXITS = /\AExits: (.+)\z/
  LISTING = /\A(You see|Present|Creatures): (.+)\z/
  TOPICS = /\AYou could ask about: (.+?)\.?\z/
  HINT = /\AType (HELP|RESTART) /
  DIALOGUE = /\A(.+?) says: "(.*)"\z/m
  CHOICES = /\AWhat do you do\? \((.+)\)\z/
  COMMANDS = /\ACommands: (.+)\z/
  REFUSAL = /\A(I don't understand|You can't |You don't (see|have) |You're not |Please answer )/
  COMBAT = /\d+ damage|\d+ health|Your health: \d+/
  BANNERS = ["GAME OVER", "GAME RESTARTED"].freeze

  LISTING_VERBS = { "You see" => "examine", "Present" => "talk to", "Creatures" => "examine" }.freeze

  module_function

  def parse(text)
    blocks = []
    speaker = nil

    paragraphs(text).each do |paragraph|
      if (match = paragraph.match(DIALOGUE))
        speaker = match[1]
        blocks << Block.new(role: :dialogue, speaker: speaker, quote: match[2])
      elsif (match = paragraph.match(CHOICES))
        blocks << choices_block(match[1])
      else
        blocks.concat(line_blocks(paragraph, speaker))
      end
    end

    blocks
  end

  def paragraphs(text)
    text.to_s.split(/\n[ \t]*\n/).map(&:strip).reject(&:empty?)
  end

  # Lines with a role of their own stand alone; the rest run together as
  # one narration paragraph.
  def line_blocks(paragraph, speaker)
    blocks = []
    plain = []

    paragraph.each_line(chomp: true) do |line|
      block = line_block(line, speaker)
      if block
        blocks << narration_block(plain) if plain.any?
        plain = []
        blocks << block
      else
        plain << line
      end
    end

    blocks << narration_block(plain) if plain.any?
    blocks
  end

  def line_block(line, speaker)
    if (match = line.match(TITLE))
      title_block(match[1])
    elsif (match = line.match(EXITS))
      names = split_names(match[1]).map(&:downcase)
      Block.new(role: :exits, label: "Exits", names: names, commands: names)
    elsif (match = line.match(LISTING))
      names = split_names(match[2])
      Block.new(role: :listing, label: match[1], names: names,
                commands: names.map { |name| "#{LISTING_VERBS.fetch(match[1])} #{name.downcase}" })
    elsif (match = line.match(TOPICS))
      topics_block(match[1], speaker)
    elsif (match = line.match(HINT))
      Block.new(role: :hint, text: line, names: [match[1]], commands: [match[1].downcase])
    elsif (match = line.match(COMMANDS))
      choices_block(match[1], label: "Commands:")
    end
  end

  def title_block(name)
    return Block.new(role: :title, text: name) unless BANNERS.include?(name)

    Block.new(role: :banner, text: name.capitalize)
  end

  def topics_block(list, speaker)
    names = split_names(list)
    commands = speaker ? names.map { |name| "ask #{speaker.downcase} about #{name.downcase}" } : []
    Block.new(role: :listing, label: "You could ask about", names: names, commands: commands)
  end

  # Options that need a word filled in, like USE [item], stay as text.
  def choices_block(list, label: "What do you do?")
    names = split_names(list)
    commands = names.map { |name| name.include?("[") ? nil : name.downcase }
    Block.new(role: :choices, label: label, names: names, commands: commands)
  end

  def narration_block(lines)
    text = lines.join("\n")
    role = if text.match?(REFUSAL)
             :refusal
           elsif text.match?(COMBAT)
             :combat
           else
             :narration
           end
    Block.new(role: role, text: text)
  end

  def split_names(list)
    list.split(",").map(&:strip).reject(&:empty?)
  end
end
