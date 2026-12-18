require "helper"

# Stand-ins for what fix 70 changes in Añil: its text input option, its
# naming screen, which reads a real keyboard or offers the cursor keyboard as
# that option says, and the prompts that read a real keyboard whatever it says.
module Graphics
  def self.width
    512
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

SCREENS = []

def pbEnterText(helptext, minlength, maxlength, initial_text = "", _mode = 0, _pokemon = nil, _nofadeout = false)
  SCREENS << [$PokemonSystem.textinput == 0 ? :keyboard : :cursor, helptext, minlength, maxlength, initial_text]
  "Pika"
end

def pbMessageFreeText(message, _currenttext, _passwordbox, _maxlength, _width = 240)
  SCREENS << [:keyboard_box, message]
  :waits_for_enter
end

def pb_message_free_text_with_on_input(message, _currenttext, _passwordbox, _maxlength, _width = 240, _on_input = nil)
  SCREENS << [:keyboard_box, message]
  :waits_for_enter
end

TestPort.load(["ports/anil/fixes/70_cursor_text_entry.rb"])
LOG = TestPort.capture { R36S.apply_fixes }

class CursorTextEntryFixTest < Minitest::Test
  def setup
    SCREENS.clear
    $PokemonSystem = PokemonSystem.new
  end

  def test_applied
    assert_match(/cursor text entry fix applied/, LOG)
  end

  def test_names_use_the_cursor_keyboard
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
    assert_equal "Pika", pbMessageFreeText("¿Qué Pokémon buscar?", "", false, 32) { flunk "a keyboard box" }
    assert_equal "Pika", pb_message_free_text_with_on_input("¿Qué objeto deseas buscar?", "", false, 32, 240,
                                                            ->(_text, _char = "") {})
    assert_equal [[:cursor, "¿Qué Pokémon buscar?", 0, 14, ""], [:cursor, "¿Qué objeto deseas buscar?", 0, 14, ""]],
                 SCREENS
  end

  def test_text_and_shorter_limits_are_kept
    pbMessageFreeText("Introduce la contraseña de 8 caracteres.", "ABC", false, 8)
    assert_equal [[:cursor, "Introduce la contraseña de 8 caracteres.", 0, 8, "ABC"]], SCREENS
  end

  def test_message_codes_are_left_out
    pbMessageFreeText("\\ts[]Busca una especie.", "", false, 100, 512)
    assert_equal [[:cursor, "Busca una especie.", 0, 14, ""]], SCREENS
  end
end
