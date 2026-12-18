# Typing with the buttons, on the game's own on-screen keyboard.
#
# Names (yours, your Pokémon's, the boxes') come from the game's naming
# screen, which has a keyboard on screen for the D-pad when Options,
# "Entrada de Texto" is "Cursor". The default, "Teclado", waits for a real
# keyboard, and so does every other prompt whatever that option says:
# searching the Bag, the Pokédex and the PC boxes, mail and Mystery Gift
# (pbMessageFreeText, pb_message_free_text_with_on_input). Without a keyboard
# the game waits there forever.
#
# This fix sends all of them to the naming screen, and drops the option from
# Options, since "Teclado" can't work. Saves keep the option as it was. A
# prompt is limited to what that screen shows, 14 characters: names and
# searches fit, mail is shorter than the game's 250. The controls are the
# game's: D-pad and A choose, B deletes, Y goes to OK.
module R36S
  module CursorTextEntry
    CURSOR = 1   # PokemonSystem#textinput: 0 "Teclado", 1 "Cursor"

    # Characters the naming screen shows: one every 24 px from x = 160.
    def self.room
      (Graphics.width - 160) / 24
    end

    # The naming screen, for a prompt: its help text is one line, without the
    # message codes (\ts[]) a message box would read.
    def self.enter(message, text, maxlength)
      prompt = message.to_s.gsub(/\\[a-z]+\[[^\]]*\]/i, "")
      pbEnterText(prompt, 0, [maxlength.to_i, room].min, text.to_s)
    end

    module Option   # prepended to PokemonSystem
      def textinput
        CURSOR
      end
    end

    module Prompts   # prepended to Object, where the game defines them
      private

      def pbMessageFreeText(message, currenttext, _passwordbox, maxlength, _width = 240)
        CursorTextEntry.enter(message, currenttext, maxlength)
      end

      def pb_message_free_text_with_on_input(message, currenttext, _passwordbox, maxlength, _width = 240,
                                             _on_input = nil)
        CursorTextEntry.enter(message, currenttext, maxlength)
      end
    end
  end
end

if defined?(PokemonSystem) && PokemonSystem.method_defined?(:textinput) &&
   %i[pbEnterText pbMessageFreeText pb_message_free_text_with_on_input].all? { |name| Object.private_method_defined?(name) }
  PokemonSystem.prepend(R36S::CursorTextEntry::Option)
  Object.prepend(R36S::CursorTextEntry::Prompts)
  MenuHandlers.remove(:options_menu, :text_input_style) if defined?(MenuHandlers)
  R36S.log("cursor text entry fix applied")
else
  R36S.log("cursor text entry fix skipped: no text entry as expected")
end
