require "helper"

# Stand-ins for what fix 70 changes in Añil: its text input option, its
# naming screen, which reads a real keyboard or offers the cursor keyboard as
# that option says, and the prompts that read a real keyboard whatever it says.
module Graphics
  def self.width
    512
  end
end

# The buttons pressed, one a frame: Input::BACK, Input::USE or a letter typed
# on the screen's keyboard.
module Input
  BACK = 2
  USE = 13

  def self.press(*frames)
    @frames = frames
  end

  def self.update
    @now = @frames.shift
  end

  def self.trigger?(button)
    @now == button
  end

  def self.letter
    @now if @now.is_a?(String)
  end

  def self.idle?
    @now.nil?
  end
end

class PokemonSystem
  attr_accessor :textinput

  def initialize
    @textinput = 0   # "Teclado", the game's default
  end
end

module MenuHandlers
  @@options = %i[text_speed text_input_style screen_size]

  def self.remove(menu, option)
    @@options.delete(option) if menu == :options_menu
  end

  def self.options
    @@options
  end
end

SOUNDS = []

def pbPlayCancelSE
  SOUNDS << :cancel
end

# The game's naming screen, reduced to its loop: B deletes, A on OK takes the
# text, a letter goes in. Out of buttons, it is still open.
class PokemonEntryScene2
  def initialize(text, minlength)
    @helper = Struct.new(:text) do
      def length
        text.length
      end

      def delete
        self.text = text[0...-1]
      end
    end.new(text.dup)
    @minlength = minlength
  end

  def pbMoveCursor
    false
  end

  def pbEntry
    loop do
      Graphics.update
      Input.update
      return :open if Input.idle?
      next if pbMoveCursor

      if Input.trigger?(Input::BACK)
        @helper.delete
        pbPlayCancelSE
      elsif Input.trigger?(Input::USE)
        return @helper.text if @helper.length >= @minlength
      elsif Input.letter
        @helper.text += Input.letter
      end
    end
  end
end

SCREENS = []

def pbEnterText(helptext, minlength, maxlength, initial_text = "", _mode = 0, _pokemon = nil, _nofadeout = false)
  SCREENS << [$PokemonSystem.textinput == 0 ? :keyboard : :cursor, helptext, minlength, maxlength, initial_text]
  PokemonEntryScene2.new(initial_text, minlength).pbEntry
end

def pbMessageFreeText(message, _currenttext, _passwordbox, _maxlength, _width = 240)
  SCREENS << [:keyboard_box, message]
  :waits_for_enter
end

def pb_message_free_text_with_on_input(message, _currenttext, _passwordbox, _maxlength, _width = 240, _on_input = nil)
  SCREENS << [:keyboard_box, message]
  :waits_for_enter
end

# The Cable Club's screen: its message box, and a room code prompt that reads
# a real keyboard
MessageBox = Struct.new(:text, :visible, :letterbyletter)

class CableClub_Scene
  attr_reader :sprites

  def initialize
    @sprites = { "messagebox" => MessageBox.new("Conectando...", false, true) }
    @dots_message = "Conectando"
  end

  def pbEnterText(helptext, _starttext, _passwordbox, _maxlength, _regex_check = nil)
    SCREENS << [:keyboard_box, helptext]
    :waits_for_enter
  end
end

TestPort.load(["ports/anil/fixes/70_cursor_text_entry.rb"])
LOG = TestPort.capture { R36S.apply_fixes }
# As in the game, where the prompt is the one the fix knows
CableClub_Scene.prepend(R36S::CursorTextEntry::RoomCode)

class CursorTextEntryFixTest < Minitest::Test
  def setup
    SCREENS.clear
    SOUNDS.clear
    $PokemonSystem = PokemonSystem.new
  end

  def search(text = "")
    pb_message_free_text_with_on_input("¿Qué objeto deseas buscar?", text, false, 32, 240, ->(_text, _char = "") {})
  end

  def room_code(text = "")
    @club = CableClub_Scene.new
    @club.pbEnterText("Código de la sala:", text, false, 8, /[0-9]/)
  end

  def test_applied
    assert_match(/cursor text entry fix applied/, LOG)
  end

  def test_names_use_the_cursor_keyboard
    Input.press("P", "i", "k", "a", Input::USE)
    assert_equal "Pika", pbEnterText("¿Cuál es tu nombre?", 1, 7)
    assert_equal [[:cursor, "¿Cuál es tu nombre?", 1, 7, ""]], SCREENS
  end

  def test_saves_keep_their_option
    assert_equal 1, $PokemonSystem.textinput
    assert_equal 0, Marshal.load(Marshal.dump($PokemonSystem)).instance_variable_get(:@textinput)
  end

  def test_options_drop_the_choice
    assert_equal %i[text_speed screen_size], MenuHandlers.options
  end

  def test_prompts_open_the_cursor_keyboard
    Input.press("P", "i", "k", "a", Input::USE)
    assert_equal "Pika", pbMessageFreeText("¿Qué Pokémon buscar?", "", false, 32) { flunk "a keyboard box" }
    Input.press("P", "i", "k", "a", Input::USE)
    assert_equal "Pika", search
    assert_equal [[:cursor, "¿Qué Pokémon buscar?", 0, 14, ""], [:cursor, "¿Qué objeto deseas buscar?", 0, 14, ""]],
                 SCREENS
  end

  def test_text_and_shorter_limits_are_kept
    Input.press(Input::USE)
    pbMessageFreeText("Introduce la contraseña de 8 caracteres.", "ABC", false, 8)
    assert_equal [[:cursor, "Introduce la contraseña de 8 caracteres.", 0, 8, "ABC"]], SCREENS
  end

  def test_message_codes_are_left_out
    Input.press(Input::USE)
    pbMessageFreeText("\\ts[]Busca una especie.", "", false, 100, 512)
    assert_equal [[:cursor, "Busca una especie.", 0, 14, ""]], SCREENS
  end

  def test_b_leaves_an_empty_prompt
    Input.press(Input::BACK, "P")
    assert_equal "", search
    assert_equal [:cancel], SOUNDS
    assert_nil R36S::CursorTextEntry.prompt_text
  end

  def test_b_deletes_then_leaves_with_the_text_the_prompt_had
    Input.press("D", Input::BACK, Input::USE)
    assert_equal "AB", search("AB")
    Input.press(Input::BACK, Input::BACK, Input::BACK)
    assert_equal "AB", search("AB")
    assert_equal %i[cancel cancel cancel cancel], SOUNDS
  end

  def test_the_room_code_only_where_its_prompt_is_the_game_s
    assert_match(/room code fix skipped: CableClub_Scene#pbEnterText differs/, LOG)
  end

  def test_the_room_code_opens_the_cursor_keyboard
    Input.press("1", "2", "3", "4", "5", "6", "7", "8", Input::USE)
    assert_equal "12345678", room_code
    assert_equal [[:cursor, "Código de la sala:", 0, 8, ""]], SCREENS
    box = @club.sprites["messagebox"]
    assert_equal ["Código de la sala:", true, false], [box.text, box.visible, box.letterbyletter]
    assert_nil @club.instance_variable_get(:@dots_message)
  end

  def test_the_room_code_keeps_only_digits
    Input.press("1", "a", "2", "-", Input::USE)
    assert_equal "12", room_code
  end

  def test_b_leaves_the_room_code_without_one
    Input.press(*[Input::BACK] * 4)
    assert_equal "", room_code("123")
    assert_equal %i[cancel] * 4, SOUNDS
  end

  def test_names_keep_b_for_deleting
    Input.press(Input::BACK, Input::BACK)
    assert_equal :open, pbEnterText("¿Cuál es tu nombre?", 0, 7)
    assert_equal %i[cancel cancel], SOUNDS
  end
end
