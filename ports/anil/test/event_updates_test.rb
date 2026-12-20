require "helper"

# Stand-ins for the game's classes, written the way Añil's scripts layer
# them (an update calling update_command, moving?, screen_x...), so that the
# fix, which does their work in one method, can be compared with them. Their
# fingerprints aren't the game's, so the fix must stand down; its modules
# are then tried on them.
module Game_Map
  TILE_WIDTH = 32
  TILE_HEIGHT = 32
  X_SUBPIXELS = 4
  Y_SUBPIXELS = 4
  REAL_RES_X = 128
  REAL_RES_Y = 128
end

module Graphics
  def self.width = 512
  def self.height = 384
end

module System
  class << self
    attr_accessor :uptime
  end
end

Temp = Struct.new(:in_menu)
MapStandIn = Struct.new(:map_id, :display_x, :display_y, :events, :side_stairs)
Player = Struct.new(:x, :y, :stair) do
  def on_stair?
    stair
  end
end

class Game_Character
  attr_accessor :x, :y, :real_x, :real_y, :pattern, :anime_count, :stop_count, :move_type, :step_anime,
                :lock_pattern, :move_timer, :jump_timer, :wait_count, :calls

  def initialize
    @x = @y = 0
    @real_x = @real_y = 0
    @width = @height = 1
    @x_offset = 0
    @sprite_size = [32, 48]
    @pattern = @original_pattern = 0
    @anime_count = @stop_count = 0
    @wait_count = 0
    @move_type = 0
    @move_speed = 3
    @move_time = 0.25
    @command_delay = 2.55
    @walk_anime = true
    @step_anime = false
    @calls = []
  end

  def moveto(x, y)
    @x = x
    @y = y
    @real_x = x * Game_Map::REAL_RES_X
    @real_y = y * Game_Map::REAL_RES_Y
  end

  def map = @map || $game_map
  def x_offset = @x_offset || 0
  def moving? = !@move_timer.nil?
  def jumping? = !@jump_timer.nil?
  def lock? = @locked

  def on_stair?
    @stair_begin_offset && @stair_start_x && @stair_start_y && @stair_end_x && @stair_end_y &&
      @stair_y_position && @stair_y_height
  end

  def screen_x
    ret = ((@real_x.to_f - map.display_x) / Game_Map::X_SUBPIXELS).round
    ret += @width * Game_Map::TILE_WIDTH / 2
    ret + x_offset
  end

  def screen_y_ground
    ((@real_y.to_f - map.display_y) / Game_Map::Y_SUBPIXELS + Game_Map::TILE_HEIGHT).round
  end

  def pattern_update_speed
    return @jump_time * 2 if jumping?
    ret = @move_time * 2
    ret *= 2 if @move_speed >= 5
    ret
  end

  def update
    return if $game_temp.in_menu
    time_now = System.uptime
    @last_update_time = time_now if !@last_update_time || @last_update_time > time_now
    @delta_t = time_now - @last_update_time
    @last_update_time = time_now
    return if @delta_t > 0.25
    @moved_last_frame = @moved_this_frame
    @stopped_last_frame = @stopped_this_frame
    @moved_this_frame = false
    @stopped_this_frame = false
    update_command
    moving? || jumping? ? update_move : update_stop
    update_pattern
  end

  def update_command
    if @wait_count > 0
      return if System.uptime - @wait_start < @wait_count
      @wait_count = 0
      @wait_start = nil
    end
    if @move_route_forcing
      move_type_custom
    elsif !@starting && !lock? && !moving? && !jumping? && @stop_count >= @command_delay
      case @move_type
      when 1 then move_type_random
      when 3 then move_type_custom
      end
    end
  end

  def update_stop
    @anime_count += @delta_t if @step_anime
    @stop_count += @delta_t if !@starting && !lock?
  end

  def update_pattern
    return if @lock_pattern
    if @moved_last_frame && !@moved_this_frame && !@step_anime
      @pattern = @original_pattern
      @anime_count = 0
      return
    end
    if !@moved_last_frame && @moved_this_frame && !@step_anime
      @pattern = (@pattern + 1) % 4 if @walk_anime
      @anime_count = 0
      return
    end
    pattern_time = pattern_update_speed / 4
    return if @anime_count < pattern_time
    @pattern = (@pattern + 1) % 4
    @anime_count -= pattern_time
  end

  # A step: starts a move that the next update_move ends
  def move_type_random
    @calls << :move_type_random
    @move_timer = 0.0
    @stop_count = 0
  end

  def move_type_custom
    @calls << :move_type_custom
  end

  def update_move
    @calls << :update_move
    @move_timer = nil
    @moved_this_frame = true
  end
end

EventData = Struct.new(:name, :id)

class Game_Event < Game_Character
  attr_accessor :trigger, :to_update, :need_refresh

  def initialize(name = "EV001")
    super()
    @event = EventData.new(name, 1)
    @trigger = 0
  end

  def name = @event.name
  def is_stair_event? = name == "Slope"
  def get_stair_data = [1, 1, 0, 1, 16]
  def over_trigger? = true

  def slope(*data)
    @calls << :slope
    @stair_begin_offset = data
    @stair_start_x = @stair_start_y = @stair_end_x = @stair_end_y = @stair_y_position = @stair_y_height = 0
  end

  def start
    @calls << :start
  end

  def refresh
    @calls << :refresh
  end

  def check_event_trigger_after_moving
    @calls << :after_moving
  end

  # Essentials' should_update?, under the off-screen events' fix
  def should_update?(recalc = false)
    return @to_update if !recalc
    @calls << :should_update
    return true if @updated_last_frame
    return true if @trigger && (@trigger == 3 || @trigger == 4)
    return true if @move_route_forcing || @moveto_happened
    return true if @event.name[/update/i]
    range = 2
    return false if screen_x - (@sprite_size[0] / 2) > Graphics.width + (range * Game_Map::TILE_WIDTH)
    return false if screen_x + (@sprite_size[0] / 2) < -range * Game_Map::TILE_WIDTH
    return false if screen_y_ground - @sprite_size[1] > Graphics.height + (range * Game_Map::TILE_HEIGHT)
    return false if screen_y_ground < -range * Game_Map::TILE_HEIGHT
    true
  end

  # The stairs' check, then Essentials'
  def check_event_trigger_auto
    $game_map.side_stairs[$game_map.map_id]&.each do |stair|
      next unless !on_stair? && (@real_x / Game_Map::REAL_RES_X).round == stair.x &&
                  (@real_y / Game_Map::REAL_RES_Y).round == stair.y && stair.is_stair_event?
      next if $game_player.x == stair.x && $game_player.y == stair.y
      slope(*stair.get_stair_data)
      break
    end
    return if on_stair? || $game_player.on_stair?
    case @trigger
    when 2
      start if $game_player.x == @x && $game_player.y == @y && !jumping? && over_trigger?
    when 3
      start
    end
  end

  # The Lens of Truth's update over the Hotfixes'
  def update
    @calls << :game_update if name.include?("#EOT")
    @to_update = should_update?(true)
    @updated_last_frame = false
    return if !@to_update
    @updated_last_frame = true
    @moveto_happened = false
    last_moving = moving?
    super
    check_event_trigger_after_moving if !moving? && last_moving
    if @need_refresh
      @need_refresh = false
      refresh
    end
    check_event_trigger_auto
  end
end

class Game_Follower < Game_Event; end

# Sprites: the base update (RPG::Sprite's) and the full one count
module RPG
  class Sprite
    attr_accessor :visible, :base_updates

    def disposed? = false

    def update
      @base_updates = (@base_updates || 0) + 1
    end
  end
end

class Scene_Map; end

class Sprite_OWShadow
  attr_reader :sprite

  def initialize(rsprite, event)
    @rsprite = rsprite
    @event = event
    @disposed = false
    @sprite = RPG::Sprite.new
  end

  def update
    @sprite.visible = @rsprite.visible && @event.shows_shadow?
  end
end

Shown = Struct.new(:tile_id, :character_name, :character_hue, :bush_depth, :transparent, :animation_id, :x, :y,
                   :jumping, :shows_shadow, :to_update) do
  def is_a?(klass) = klass == Game_Event || super
  def jumping? = jumping
  def shows_shadow? = shows_shadow
  def should_update?(_recalc = false) = to_update
end

class Sprite_Character < RPG::Sprite
  attr_accessor :full_updates, :charbitmap, :steps, :ow_shadow, :animations, :ombrelist

  def initialize(character, graphic: true)
    @character = character
    @charbitmap = graphic ? :bitmap : nil
    @animations = []
    @loopAnimations = []
    @ombrelist = []
    @full_updates = 0
    @visible = true
    @ow_shadow = Sprite_OWShadow.new(self, character)
  end

  # The game's layers, as one: what they would set
  def update
    @full_updates += 1
    update_base
    @tile_id = @character.tile_id
    @character_name = @character.character_name
    @character_hue = @character.character_hue
    @oldbushdepth = @character.bush_depth
    @visible = !@character.transparent if @charbitmap
    @old_x = @character.x
    @old_y = @character.y
    @ow_shadow.update
  end

  def update_base
    RPG::Sprite.instance_method(:update).bind_call(self)
  end
end

TestPort.load(%w[ports/anil/fixes/30_offscreen_events.rb ports/anil/fixes/31_event_updates.rb])
LOG = TestPort.capture { R36S.apply_fixes }
# As in the game: the off-screen events' fix, then this one
Game_Event.prepend(R36S::OffscreenEvents)
Game_Event.prepend(R36S::EventUpdates)
R36S::HiddenSprites.const_set(:RPG_SPRITE_UPDATE, RPG::Sprite.instance_method(:update))
Sprite_OWShadow.include(R36S::HiddenShadow)
Sprite_Character.prepend(R36S::OffscreenSprites)
Sprite_Character.prepend(R36S::HiddenSprites)

class EventUpdatesFixTest < Minitest::Test
  STANDIN_UPDATE = Game_Event.instance_method(:update).super_method

  def setup
    $game_temp = Temp.new(false)
    $game_map = MapStandIn.new(4, 0, 0, {}, {})
    $game_player = Player.new(8, 6, nil)
    $scene = Scene_Map.new
    System.uptime = 1000.0
  end

  def event(name = "EV001", at: [5, 5])
    e = Game_Event.new(name)
    e.moveto(*at)
    e
  end

  # The event's state, without the calls it made
  def state(e)
    e.instance_variables.reject { |v| v == :@calls }.to_h { |v| [v, e.instance_variable_get(v)] }
  end

  # Runs the fix's update and the stand-ins' on twins, frame by frame
  def assert_same_as_layers(make, frames: 120, step: 1.0 / 30)
    fixed = make.call
    layered = make.call
    frames.times do |i|
      System.uptime = 1000.0 + ((i + 1) * step)
      yield(i) if block_given?
      fixed.update
      STANDIN_UPDATE.bind_call(layered)
      assert_equal state(layered), state(fixed), "frame #{i}"
      # Calls the fix makes, should_update? and the Lens of Truth's own aside
      assert_equal layered.calls - %i[game_update should_update], fixed.calls, "frame #{i}"
    end
  end

  def test_stands_down_unless_the_methods_are_the_game_s
    assert_match(/event updates fix skipped/, LOG)
    assert_match(/hidden sprites fix skipped/, LOG)
  end

  def test_it_expects_the_off_screen_events_fix_as_it_is
    assert_includes R36S::EventUpdates::STOCK,
                    ["Game_Event", :should_update?, "R36S::OffscreenEvents",
                     R36S.instructions_crc(R36S::OffscreenEvents, :should_update?)]
    assert_includes R36S::HiddenSprites::STOCK,
                    ["Sprite_Character", :update, "R36S::OffscreenSprites",
                     R36S.instructions_crc(R36S::OffscreenSprites, :update)]
  end

  def test_the_screen_check_is_the_game_s_wherever_the_event_and_camera_are
    e = event
    [0, 3, 37.5, 129, -64.25].each do |dx|
      [0, 2, 1.75, 255].each do |dy|
        (-3..22).each do |x|
          (-3..18).each do |y|
            $game_map.display_x = (dx * 128) + 1
            $game_map.display_y = dy * 128
            e.moveto(x, y)
            expected = e.should_update?(true)
            assert_equal expected, e.send(:r36s_should_update, e.name), "#{x},#{y} display #{dx},#{dy}"
          end
        end
      end
    end
  end

  def test_a_still_event_near_the_screen
    assert_same_as_layers(-> { event })
  end

  def test_an_animated_event_advances_its_pattern_with_time
    assert_same_as_layers(-> { event.tap { |e| e.step_anime = true } })
  end

  def test_a_wandering_event_moves_when_its_wait_is_over
    assert_same_as_layers(-> { event.tap { |e| e.move_type = 1 } }, frames: 200)
  end

  def test_an_event_leaving_and_coming_back_on_screen
    assert_same_as_layers(-> { event }, frames: 90) do |i|
      $game_map.display_x = (i % 45) * 64
    end
  end

  def test_a_pause_in_a_menu_and_a_long_frame
    assert_same_as_layers(-> { event.tap { |e| e.step_anime = true } }, frames: 60) do |i|
      $game_temp.in_menu = (20..25).cover?(i)
      System.uptime += 0.5 if i == 40
    end
  end

  def test_event_touch_starts_with_the_player_on_it
    assert_same_as_layers(-> { event(at: [8, 6]).tap { |e| e.trigger = 2 } }, frames: 3)
    e = event(at: [8, 6])
    e.trigger = 2
    e.update
    assert_includes e.calls, :start
  end

  def test_an_event_on_a_side_stair_s_tile_takes_to_it
    stair = event("Slope", at: [5, 5])
    $game_map.side_stairs[4] = [stair]
    e = event
    e.update
    assert_includes e.calls, :slope
    # On the stair, the screen check is the game's own
    e.calls.clear
    e.update
    assert_includes e.calls, :should_update
  end

  def test_a_refresh_and_a_finished_step
    assert_same_as_layers(-> { event }, frames: 4) do |i|
      [*$game_map.events.values].each {}
      @made ||= []
    end
    e = event
    e.need_refresh = true
    e.move_timer = 0.0
    e.update
    assert_equal %i[update_move after_moving refresh], e.calls
  end

  def test_lens_of_truth_events_and_followers_update_as_before
    e = event("#EOT HIDE")
    e.update
    assert_includes e.calls, :game_update
    f = Game_Follower.new
    f.moveto(5, 5)
    f.update
    assert_includes f.calls, :should_update
  end
end

class HiddenSpritesFixTest < Minitest::Test
  def setup
    $scene = Scene_Map.new
    @event = Shown.new(0, "FlechaSalida", 0, 0, true, 0, 5, 5, false, false, true)
    @sprite = Sprite_Character.new(@event)
    @sprite.update
  end

  def updates
    [@sprite.full_updates, @sprite.base_updates]
  end

  def test_a_transparent_event_s_sprite_only_updates_its_base
    3.times { @sprite.update }
    assert_equal [1, 4], updates
  end

  def test_an_event_without_a_graphic_likewise
    @event.transparent = false
    sprite = Sprite_Character.new(@event, graphic: false)
    sprite.update
    3.times { sprite.update }
    assert_equal [1, 4], [sprite.full_updates, sprite.base_updates]
  end

  def test_anything_that_could_show_updates_it_fully
    changes = [-> { @event.transparent = false }, -> { @event.character_name = "other" },
               -> { @event.bush_depth = 12 }, -> { @event.animation_id = 3 }, -> { @sprite.animations << :anim },
               -> { @sprite.steps = [:footprint] }, -> { @event.x += 1 }, -> { @event.jumping = true },
               -> { @sprite.visible = true }, -> { @sprite.ombrelist << :shadow }]
    changes.each do |change|
      setup
      change.call
      @sprite.update
      assert_equal 2, @sprite.full_updates
    end
  end

  def test_a_shadow_showing_keeps_it_updating
    @event.transparent = false
    sprite = Sprite_Character.new(@event, graphic: false)
    @event.shows_shadow = true
    sprite.update
    sprite.update
    assert_equal 2, sprite.full_updates
  end

  def test_an_event_off_screen_is_left_to_the_off_screen_fix
    @event.to_update = false
    3.times { @sprite.update }
    assert_equal [1, 1], updates
  end
end
