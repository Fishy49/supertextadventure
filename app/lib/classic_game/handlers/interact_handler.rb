# frozen_string_literal: true

module ClassicGame
  module Handlers
    class InteractHandler < BaseHandler
      def handle(command)
        case command[:verb]
        when :talk then talk(command[:target], command[:modifier])
        when :give then give(command[:target], command[:modifier])
        end
      end

      private

        # "ask X about Y" gives X and Y; "talk to X about Y" puts all of it in the modifier
        def talk(target, modifier)
          name, topic_name = target.present? ? [target, modifier] : modifier.to_s.split(" about ", 2)
          return failure("Talk to whom?") if name.blank?

          npc_id, npc = find_npc(name)
          return talk_to_creature(name) unless npc

          dialogue = npc["dialogue"]
          return failure("#{npc['name']} doesn't seem interested in talking.") unless dialogue
          return discuss(npc_id, npc, topic_name) if topic_name.present?

          state.set_flag(dialogue["sets_flag"], true) if dialogue["sets_flag"]
          says(npc, dialogue["greeting"] || dialogue["default"] || "#{npc['name']} nods at you.")
        end

        def talk_to_creature(name)
          _, creature = find_creature(name)
          return failure("You don't see anyone like that here.") unless creature

          success(creature["talk_text"] || "It has no clue what you're saying.")
        end

        def discuss(npc_id, npc, topic_name)
          topics = npc["dialogue"]["topics"] || {}
          topic_id = Naming.find(topics, topic_name)
          return failure("#{npc['name']} doesn't know anything about that.") unless topic_id

          topic = topics[topic_id]
          refusal = topic["locked_text"] || npc["dialogue"]["default"] || "I wouldn't know anything about that."
          return says(npc, refusal) if topic_locked?(npc_id, topic_id, topics)

          state.set_flag(topic["sets_flag"], true) if topic["sets_flag"]
          followups = Array(topic["leads_to"])
          followups.each { |id| state.set_flag("dialogue_unlocked_#{npc_id}_#{id}", true) }
          says(npc, topic["text"], followups)
        end

        def says(npc, text, followups = [])
          hint = "\n\nYou could ask about: #{followups.join(', ')}." if followups.any?
          success("#{npc['name']} says: \"#{text}\"#{hint}")
        end

        def topic_locked?(npc_id, topic_id, topics)
          topic = topics[topic_id]
          return true if topic["requires_flag"] && !state.get_flag(topic["requires_flag"])
          return true if topic["requires_item"] && !item?(topic["requires_item"])
          return false if state.get_flag("dialogue_unlocked_#{npc_id}_#{topic_id}")
          # Set by dice rolls, and in games saved before the flag named the NPC
          return false if state.get_flag("dialogue_unlocked_#{topic_id}")

          topics_behind_others(topics).include?(topic_id)
        end

        # Follows leads_to from the topics nothing leads to. Topics that only
        # lead to each other have no way in, so they do not count as locked.
        def topics_behind_others(topics)
          followups = ->(ids) { ids.flat_map { |id| Array(topics.dig(id, "leads_to")) - [id] } }
          found = []
          step = followups.call(topics.keys - followups.call(topics.keys))
          while step.any?
            found |= step
            step = followups.call(step) - found
          end
          found
        end

        def give(item_name, npc_name)
          return failure("Give what to whom?") if item_name.blank? || npc_name.blank?

          item_id, item = find_carried_item(item_name)
          return failure("You don't have that item.") unless item

          _, npc = find_npc(npc_name)
          return failure("You don't see anyone like that here.") unless npc
          return failure("#{npc['name']} doesn't want that.") unless npc["accepts_item"] == item_id

          use_up(item_id)
          state.set_flag(npc["sets_flag"], true) if npc["sets_flag"]
          thanks = npc["accept_message"] || "#{npc['name']} accepts the #{item['name']}."
          reward = npc["gives_item"]
          return success(thanks) unless reward

          player["inventory"] << reward
          success("#{thanks} In return, #{npc['name']} gives you a #{state.names('items', [reward]).first}.")
        end
    end
  end
end
