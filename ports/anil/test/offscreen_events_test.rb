require "helper"

# A stand-in for Game_Event whose should_update? isn't Essentials' (its
# fingerprint differs), so the fix must stand down; OffscreenEvents is then
# tried over a should_update? that, like Essentials', is true while the
# flag is set and otherwise when the event is on screen.
class Game_Event
  attr_accessor :on_screen, :moving, :jumping, :updated_last_frame

  def should_update?(recalc = false)
    return @to_update if !recalc
    return true if @updated_last_frame
    on_screen
  end

  def update
    @to_update = should_update?(true)
    @updated_last_frame = false
    return if !@to_update
    @updated_last_frame = true
  end

  def moving?
    moving
  end

  def jumping?
    jumping
  end
end

# Sprite_Character, with updates that count: the fix must stand down, its
# methods not the plugins'; OffscreenSprites is then tried on it.
class Sprite_Character
  attr_accessor :updates, :steps

  def initialize(character)
    @character = character
    @ombrelist = []
    @updates = 0
  end

  def update
    @updates += 1
  end
end

TestPort.load(["ports/anil/fixes/30_offscreen_events.rb"])
LOG = TestPort.capture { R36S.apply_fixes }
Game_Event.prepend(R36S::OffscreenEvents)
Sprite_Character.prepend(R36S::OffscreenSprites)

class OffscreenEventsFixTest < Minitest::Test
  def setup
    @event = Game_Event.new
    @event.on_screen = true
    @event.update
  end

  def test_stands_down_unless_should_update_is_essentials
    assert_match(/off-screen events fix skipped/, LOG)
  end

  def test_an_event_that_left_the_screen_stops_updating
    @event.on_screen = false
    @event.update
    refute @event.should_update?
    refute @event.updated_last_frame
  end

  def test_it_finishes_its_step_or_jump_first
    @event.on_screen = false
    [[true, false], [false, true]].each do |moving, jumping|
      @event.moving = moving
      @event.jumping = jumping
      @event.update
      assert @event.should_update?
    end
    @event.jumping = false
    @event.update
    refute @event.should_update?
  end

  def test_the_flag_is_left_as_it_was
    @event.on_screen = false
    assert_equal false, @event.should_update?(true)
    assert @event.updated_last_frame
  end
end

class OffscreenSpritesFixTest < Minitest::Test
  def setup
    @event = Game_Event.new
    @event.on_screen = true
    @event.update
    @sprite = Sprite_Character.new(@event)
  end

  def test_stands_down_unless_the_methods_are_the_plugins
    assert_match(/off-screen sprites fix skipped/, LOG)
  end

  def test_a_paused_event_s_sprite_updates_once_then_waits
    @event.on_screen = false
    @event.update
    3.times { @sprite.update }
    assert_equal 1, @sprite.updates
    @event.on_screen = true
    @event.update
    @sprite.update
    assert_equal 2, @sprite.updates
  end

  def test_footprints_and_dynamic_shadows_keep_it_updating
    @event.on_screen = false
    @event.update
    @sprite.update
    @sprite.steps = [:footprint]
    @sprite.update
    @sprite.steps = []
    @sprite.instance_variable_get(:@ombrelist) << :shadow
    @sprite.update
    assert_equal 3, @sprite.updates
  end

  def test_the_player_s_sprite_always_updates
    sprite = Sprite_Character.new(Object.new)
    3.times { sprite.update }
    assert_equal 3, sprite.updates
  end
end
