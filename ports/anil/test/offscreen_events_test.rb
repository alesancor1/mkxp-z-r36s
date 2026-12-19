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

TestPort.load(["ports/anil/fixes/30_offscreen_events.rb"])
LOG = TestPort.capture { R36S.apply_fixes }
Game_Event.prepend(R36S::OffscreenEvents)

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
