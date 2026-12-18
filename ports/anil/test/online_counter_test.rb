require "helper"

# Stand-ins for mkxp-z's Table, RPG classes and load_data, with a Pokémon
# Centre laid out as in Añil.
class Table
  def initialize(xsize, ysize, zsize)
    @xsize = xsize
    @ysize = ysize
    @cells = Array.new(xsize * ysize * zsize, 0)
  end

  def [](x, y, z)
    @cells[x + ((y + (z * @ysize)) * @xsize)]
  end

  def []=(x, y, z, value)
    @cells[x + ((y + (z * @ysize)) * @xsize)] = value
  end
end

module RPG
  Map = Struct.new(:data, :events)
  Event = Struct.new(:name, :pages)
  Page = Struct.new(:list)
  EventCommand = Struct.new(:code, :parameters)
end

def centre
  data = Table.new(22, 21, 3)
  [[3, 5, 1, 1099], [4, 5, 1, 1100], [5, 5, 1, 1101], [3, 6, 1, 1107], [4, 6, 1, 1108],
   [5, 6, 1, 1109], [3, 6, 2, 391], [3, 7, 2, 399], [10, 2, 1, 1099]].each { |x, y, z, tile| data[x, y, z] = tile }
  calls = ->(*ids) { ids.map { |id| RPG::Page.new([RPG::EventCommand.new(117, [id])]) } }
  RPG::Map.new(data, {
    1 => RPG::Event.new("Asistente Centro Pokemon".b, calls[12]),
    2 => RPG::Event.new("Repartidor".b, calls[18, 19, 20]),
    3 => RPG::Event.new("Asistente Centro Pokemon".b, calls[4])   # the other counter
  })
end

MAPS = Hash.new { |_maps, path| raise "no #{path}" }
module Kernel
  module_function

  def load_data(path, raw = false)
    raw ? "bytes" : MAPS[path].call
  end
end

TestPort.load(["ports/anil/fixes/60_online_counter.rb"])
LOG = TestPort.capture { R36S.apply_fixes }

class OnlineCounterFixTest < Minitest::Test
  def test_applied
    assert_match(/online counter fix applied/, LOG)
  end

  def test_removes_the_online_counter
    MAPS["Data/Map031.rxdata"] = -> { centre }
    map = nil
    log = TestPort.capture { map = load_data("Data/Map031.rxdata") }
    assert_equal [3], map.events.keys
    assert_equal [0, 0, 0, 0, 0, 0], [[3, 5, 1], [4, 5, 1], [5, 5, 1], [3, 6, 1], [4, 6, 1], [5, 6, 1]].map { |c| map.data[*c] }
    assert_equal [925, 926, 925, 926, 933, 934, 933, 934, 941, 942, 941, 942],
                 [6, 7, 8].flat_map { |y| (3..6).map { |x| map.data[x, y, 2] } }
    assert_equal 1099, map.data[10, 2, 1]
    assert_equal "[r36s] map 31: online counter removed\n", log
  end

  def test_leaves_other_maps
    MAPS["Data/Map132.rxdata"] = -> { centre }
    assert_equal [1, 2, 3], load_data("Data/Map132.rxdata").events.keys
    assert_equal "bytes", load_data("Data/Map132.rxdata", true)
  end

  def test_leaves_a_centre_laid_out_differently
    MAPS["Data/Map036.rxdata"] = -> { centre.tap { |map| map.data[3, 6, 2] = 0 } }
    map = nil
    log = TestPort.capture { map = load_data("Data/Map036.rxdata") }
    assert_equal [1, 2, 3], map.events.keys
    assert_equal 1099, map.data[3, 5, 1]
    assert_equal "[r36s] map 36: not as expected, online counter kept\n", log
  end
end
