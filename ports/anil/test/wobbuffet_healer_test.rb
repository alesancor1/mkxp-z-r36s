require "helper"

# Stand-ins for mkxp-z's RPG classes and load_data, with Cerulean Cave's
# Nurse Joy as in Añil: she heals until switch 229, then has an empty page.
module RPG
  Map = Struct.new(:events)
  Event = Struct.new(:name, :pages)
  Page = Struct.new(:graphic, :step_anime, :list)
  Graphic = Struct.new(:character_name)
  EventCommand = Struct.new(:code, :indent, :parameters)
end

def cave
  command = ->(code, indent, *parameters) { RPG::EventCommand.new(code, indent, parameters) }
  heal = RPG::Page.new(RPG::Graphic.new("enfermera".b), false, [
    command[101, 0, "¡Hola! Soy una enfermera Joy.".b],
    command[101, 0, "¿Quieres curar a tus Pokémon?"],
    command[102, 0, %w[Sí No], 2], command[402, 0, 0, "Sí"],
    command[314, 1, 0], command[101, 1, "¡Ánimo con tu viaje!".b], command[0, 1],
    command[402, 0, 1, "No"], command[0, 1], command[404, 0], command[0, 0]
  ])
  gone = RPG::Page.new(RPG::Graphic.new("".b), false, [command[0, 0]])
  RPG::Map.new({ 26 => RPG::Event.new("EV026".b, [heal, gone]) })
end

MAPS = Hash.new { |_maps, path| raise "no #{path}" }
module Kernel
  module_function

  def load_data(path)
    MAPS[path].call
  end
end

TestPort.load(["ports/anil/fixes/61_wobbuffet_healer.rb"])
LOG = TestPort.capture { R36S.apply_fixes }

class WobbuffetHealerFixTest < Minitest::Test
  def setup
    R36S::WobbuffetHealer.instance_variable_set(:@logged, nil)
  end

  def test_applied
    assert_match(/Wobbuffet healer fix applied/, LOG)
  end

  def test_a_wobbuffet_heals_and_stays
    MAPS["Data/Map170.rxdata"] = -> { cave }
    event = nil
    log = TestPort.capture { event = load_data("Data/Map170.rxdata").events[26] }
    assert_equal 1, event.pages.size
    page = event.pages[0]
    assert_equal ["202", true], [page.graphic.character_name, page.step_anime]
    assert_equal [101, 101, 102, 402, 314, 0, 402, 0, 404, 0], page.list.map(&:code)
    greeting = page.list[0].parameters[0]
    assert_equal ["¡Este Wobbuffet ha aprendido Enfermería Pokémon!".b, Encoding::BINARY], [greeting.b, greeting.encoding]
    assert_equal "[r36s] map 170: Wobbuffet heals\n", log
  end

  def test_leaves_her_when_she_changed
    MAPS["Data/Map170.rxdata"] = -> { cave.tap { |map| map.events[26].pages[0].list.delete_at(5) } }
    event = nil
    log = TestPort.capture { event = load_data("Data/Map170.rxdata").events[26] }
    assert_equal ["enfermera", 2], [event.pages[0].graphic.character_name, event.pages.size]
    assert_equal "[r36s] map 170: not as expected, Nurse Joy kept\n", log
  end

  def test_leaves_other_maps
    MAPS["Data/Map171.rxdata"] = -> { cave }
    assert_equal 2, load_data("Data/Map171.rxdata").events[26].pages.size
  end
end
