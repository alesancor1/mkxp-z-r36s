require "helper"

# Stand-ins: event handlers stored as Essentials v21 stores them, a grass
# rustling handler that adds its rustle twice as Añil's does (and a purple
# one on map 174), and a spriteset that records the animations added. They
# aren't the game's (their fingerprints differ), so the fix must stand down;
# its parts are then tried on them.
class NamedEvent
  def initialize
    @callbacks = {}
  end

  def add(key, proc)
    @callbacks[key] = proc unless @callbacks.has_key?(key)
  end

  def trigger(*args)
    @callbacks.each_value { |callback| callback.call(*args) }
  end
end

module EventHandlers
  @@events = {}

  def self.add(event, key, proc)
    @@events[event] = NamedEvent.new unless @@events.has_key?(event)
    @@events[event].add(key, proc)
  end

  def self.trigger(event, *args)
    @@events[event]&.trigger(*args)
  end
end

class Spriteset_Map
  attr_reader :added

  def initialize
    @added = []
  end

  def addUserAnimation(anim_id, x, y, tinting = false, height = 3)
    @added << [anim_id, x, y, tinting, height]
    @added.size
  end
end

Step = Struct.new(:spriteset, :map_id, :tiles)
ORDER = []
EventHandlers.add(:on_step_taken, :first, proc { |_step| ORDER << :first })
EventHandlers.add(:on_step_taken, :grass_rustling, proc { |step|
  ORDER << :grass_rustling
  step.tiles.each do |x, y|
    step.spriteset.addUserAnimation(1, x, y, true, 1)
    if step.map_id == 174
      step.spriteset.addUserAnimation(24, x, y, true, 1)
    else
      step.spriteset.addUserAnimation(1, x, y, true, 1)
    end
  end
})
EventHandlers.add(:on_step_taken, :last, proc { |step|
  ORDER << :last
  raise "stepped on a trap" if step.map_id == 666
})

TestPort.load(["ports/anil/fixes/42_grass_rustle.rb"])
LOG = TestPort.capture { R36S.apply_fixes }
HANDLERS = R36S::GrassRustle.handlers
HANDLERS[:grass_rustling] = R36S::GrassRustle.wrap(HANDLERS[:grass_rustling])
Spriteset_Map.prepend(R36S::GrassRustle::Once)

class GrassRustleFixTest < Minitest::Test
  def setup
    ORDER.clear
  end

  def step(map_id, *tiles)
    spriteset = Spriteset_Map.new
    EventHandlers.trigger(:on_step_taken, Step.new(spriteset, map_id, tiles))
    spriteset.added
  end

  def test_skipped_unless_the_handler_is_the_game_s
    assert_match(/grass rustle fix skipped: the grass rustling handler differs/, LOG)
  end

  def test_one_rustle_a_tile_where_the_game_adds_the_same_twice
    assert_equal [[1, 5, 7, true, 1]], step(3, [5, 7])
    assert_equal [[1, 5, 7, true, 1], [1, 6, 7, true, 1]], step(3, [5, 7], [6, 7])
    assert_equal %i[first grass_rustling last], ORDER.uniq
  end

  def test_map_174_keeps_its_purple_rustle
    assert_equal [[1, 5, 7, true, 1], [24, 5, 7, true, 1]], step(174, [5, 7])
  end

  def test_other_animations_are_added_as_before
    spriteset = Spriteset_Map.new
    2.times { spriteset.addUserAnimation(1, 5, 7, true, 1) }
    assert_equal 2, spriteset.added.size
    refute R36S::GrassRustle.running
  end

  def test_done_even_when_a_handler_raises
    assert_raises(RuntimeError) { step(666, [1, 1]) }
    refute R36S::GrassRustle.running
    assert_nil R36S::GrassRustle.last
  end
end
