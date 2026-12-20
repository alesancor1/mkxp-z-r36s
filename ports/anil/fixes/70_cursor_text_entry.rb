# Typing with the buttons, on the game's own on-screen keyboard.
#
# Names (yours, your Pokémon's, the boxes') come from the game's naming
# screen, which has a keyboard on screen for the D-pad when Options,
# "Entrada de Texto" is "Cursor". The default, "Teclado", waits for a real
# keyboard, and so does every other prompt whatever that option says:
# searching the Bag, the Pokédex and the PC boxes, mail and Mystery Gift
# (pbMessageFreeText, pb_message_free_text_with_on_input), and the Cable
# Club's room code (its screen's own pbEnterText). Without a keyboard the
# game waits there forever.
#
# This fix sends all of them to the naming screen, and drops the option from
# Options, since "Teclado" can't work. Saves keep the option as it was. A
# prompt is limited to what that screen shows, 14 characters: names and
# searches fit, mail is shorter than the game's 250. The controls are the
# game's: D-pad and A choose, B deletes, X goes to OK. The screen has no
# cancel, which a prompt had in Esc: there, B with nothing left to delete
# leaves, and the prompt gets back the text it started with. The room code
# gets back none, as Esc gave there, so the game asks whether to leave, and
# keeps only the digits, the only keys its box took.
module R36S
  module CursorTextEntry
    CURSOR = 1   # PokemonSystem#textinput: 0 "Teclado", 1 "Cursor"

    # CableClub_Scene#pbEnterText, as the game has it
    ROOM_CODE = 0x2b2c2df6

    class << self
      # While a prompt is open: the text B gives back.
      attr_reader :prompt_text
    end

    # Characters the naming screen shows: one every 24 px from x = 160.
    def self.room
      (Graphics.width - 160) / 24
    end

    # The naming screen, for a prompt: its help text is one line, without the
    # message codes (\ts[]) a message box would read. B with nothing left to
    # delete gives back cancel.
    def self.enter(message, text, maxlength, cancel: text)
      prompt = message.to_s.gsub(/\\[a-z]+\[[^\]]*\]/i, "")
      @prompt_text = cancel.to_s
      pbEnterText(prompt, 0, [maxlength.to_i, room].min, text.to_s)
    ensure
      @prompt_text = nil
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

    module RoomCode   # prepended to CableClub_Scene, the Cable Club's screen
      def pbEnterText(helptext, starttext, _passwordbox, maxlength, regex_check = nil)
        # As the game's: the screen's message box shows the help text
        @dots_message = nil
        box = @sprites["messagebox"]
        box.text = helptext
        box.visible = true
        box.letterbyletter = false
        text = CursorTextEntry.enter(helptext, starttext, maxlength, cancel: "")
        regex_check ? text.each_char.grep(regex_check).join : text
      end
    end

    module Screen   # prepended to PokemonEntryScene2, the naming screen
      def pbEntry
        text = CursorTextEntry.prompt_text
        return super if text.nil?

        @r36s_prompt = true
        catch(:r36s_leave) { return super }
        Input.update   # as the game's pbEntry does when it ends
        text
      ensure
        @r36s_prompt = false
      end

      # pbEntry calls it first on every frame, before it reads B.
      def pbMoveCursor
        if @r36s_prompt && @helper.length.zero? && Input.trigger?(Input::BACK)
          pbPlayCancelSE
          throw :r36s_leave
        end
        super
      end
    end
  end
end

if defined?(PokemonSystem) && PokemonSystem.method_defined?(:textinput) &&
   %i[pbEnterText pbMessageFreeText pb_message_free_text_with_on_input].all? { |name| Object.private_method_defined?(name) } &&
   defined?(PokemonEntryScene2) && %i[pbEntry pbMoveCursor].all? { |name| PokemonEntryScene2.method_defined?(name) }
  PokemonSystem.prepend(R36S::CursorTextEntry::Option)
  Object.prepend(R36S::CursorTextEntry::Prompts)
  PokemonEntryScene2.prepend(R36S::CursorTextEntry::Screen)
  MenuHandlers.remove(:options_menu, :text_input_style) if defined?(MenuHandlers)
  R36S.log("cursor text entry fix applied")
  if defined?(CableClub_Scene) && R36S.instructions_crc(CableClub_Scene, :pbEnterText) == R36S::CursorTextEntry::ROOM_CODE
    CableClub_Scene.prepend(R36S::CursorTextEntry::RoomCode)
    R36S.log("room code fix applied")
  else
    R36S.log("room code fix skipped: CableClub_Scene#pbEnterText differs")
  end
else
  R36S.log("cursor text entry fix skipped: no text entry as expected")
end
