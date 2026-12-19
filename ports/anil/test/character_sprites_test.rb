require "helper"

# Stand-ins: a sprite that records the properties set on it, a scene, and a
# shadow updating its sprite from a character sprite as Overworld Shadows EX
# does. Sprite_Character isn't defined, so the fix must stand down.
class Sprite
  PROPS = %i[bitmap x y ox oy z zoom_x zoom_y opacity visible].freeze
  attr_reader :sets

  def initialize(*)
    @sets = []
    @disposed = false
    PROPS.each { |p| instance_variable_set(:"@#{p}", 0) }
  end

  PROPS.each do |p|
    attr_reader p

    define_method(:"#{p}=") do |v|
      @sets << p
      instance_variable_set(:"@#{p}", v)
    end
  end

  def disposed?
    @disposed
  end
end

class Scene_Map; end
$scene = Scene_Map.new

Event = Struct.new(:jumping, :shows_shadow, :screen_z_value) do
  def jumping?
    jumping
  end

  def shows_shadow?
    shows_shadow
  end

  def screen_z(_height)
    screen_z_value
  end
end

ShadowBitmap = Struct.new(:bitmap, :width, :height) do
  def update; end
end

class Sprite_OWShadow
  attr_reader :sprite

  def initialize(rsprite, event)
    @rsprite = rsprite
    @event = event
    @ow_shadow_bitmap = ShadowBitmap.new(:shadow, 32, 16)
    @disposed = false
  end

  def disposed?
    @disposed
  end

  def update
    return if disposed? || !$scene.is_a?(Scene_Map)
    return @sprite.x = -1 if @event.jumping?
    @sprite = Sprite.new if !@sprite
    @sprite.bitmap = @ow_shadow_bitmap.bitmap
    @sprite.x = @rsprite.x
    @sprite.y = @rsprite.y
    @sprite.ox = @ow_shadow_bitmap.width / 2
    @sprite.oy = @ow_shadow_bitmap.height - 2
    @sprite.z = @event.screen_z(@ow_shadow_bitmap.height) - 1
    @sprite.zoom_x = @rsprite.zoom_x
    @sprite.zoom_y = @rsprite.zoom_y
    @sprite.opacity = @rsprite.opacity
    @sprite.visible = @rsprite.visible && @event.shows_shadow?
  end
end

TestPort.load(["ports/anil/fixes/40_character_sprites.rb"])
LOG = TestPort.capture { R36S.apply_fixes }
Sprite_OWShadow.prepend(R36S::OWShadowSprite)

class CharacterSpritesFixTest < Minitest::Test
  def setup
    @rsprite = Sprite.new
    @rsprite.visible = true
    @event = Event.new(false, true, 10)
    @shadow = Sprite_OWShadow.new(@rsprite, @event)
    @shadow.update
  end

  def state
    Sprite::PROPS.map { |p| @shadow.sprite.send(p) }
  end

  def test_stands_down_without_the_game_methods
    assert_match(/character sprites fix skipped: Sprite_Character#shadow_update, .* differ/, LOG)
  end

  def test_first_update_sets_everything
    assert_equal Sprite::PROPS, @shadow.sprite.sets
  end

  def test_sets_only_what_changed
    @shadow.sprite.sets.clear
    @shadow.update
    assert_empty @shadow.sprite.sets
    @rsprite.x = 40
    @event.screen_z_value = 12
    @shadow.update
    assert_equal %i[x z], @shadow.sprite.sets
    assert_equal [:shadow, 40, 0, 16, 14, 11, 0, 0, 0, true], state
  end

  def test_full_update_after_a_jump
    @event.jumping = true
    @shadow.update
    assert_equal(-1, @shadow.sprite.x)
    @event.jumping = false
    @shadow.sprite.sets.clear
    @shadow.update
    assert_equal Sprite::PROPS, @shadow.sprite.sets
    assert_equal 0, @shadow.sprite.x
  end
end
