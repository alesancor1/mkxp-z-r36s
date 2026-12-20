require "helper"

# Stand-ins for mkxp-z's sprites and bitmaps and for Essentials v21's
# animation classes. They aren't Essentials' own (their fingerprints differ),
# so the fix must stand down; its parts are then tried on them.
class Sprite
  attr_accessor :bitmap, :visible, :x, :y
  attr_reader :viewport

  def initialize(viewport = nil)
    @viewport = viewport
    @x = 0
    @y = 0
    @visible = true
  end
end

class Bitmap
  def initialize(_width, _height)
    @disposed = false
  end

  def dispose
    @disposed = true
  end

  def disposed?
    @disposed
  end
end

class BitmapWrapper < Bitmap
  attr_accessor :never_dispose

  def dispose
    super unless never_dispose
  end
end

module RPG
  class Sprite < ::Sprite
    attr_reader :animations, :played

    def initialize(viewport = nil)
      super
      @animations = []
    end

    def animation(animation, hit, height)
      @played = [animation, hit, height]
    end
  end
end

class AnimationSprite < RPG::Sprite
  attr_reader :coords, :tinted

  def initialize(_anim_id, _map, _tile_x, _tile_y, viewport = nil, _tinting = false, _height = 3)
    super(viewport)
    self.bitmap = Bitmap.new(1, 1)
  end

  def setCoords
    @coords = [@tileX, @tileY]
  end

  def tint
    @tinted = true
  end
end

class SpriteAnimation
  @@_animations = []
  @@_reference_count = {}
  attr_reader :updated, :cleared

  def initialize(sprite)
    @sprite = sprite
  end

  def viewport
    @sprite.viewport
  end

  def x
    @sprite.x
  end

  def y
    @sprite.y
  end

  def animation(_animation, _hit, _height = 3); end

  def x=(_x); end

  def y=(_y); end

  def dispose_animation
    @cleared = true
  end

  def update_animation
    @updated = true
  end
end

ANIMATION_BITMAPS = {}
def pbGetAnimation(name, _hue)
  ANIMATION_BITMAPS[name] ||= Bitmap.new(960, 192)
end

def pbDayNightTint(sprite)
  sprite.tint
end

module System
  def self.uptime
    0.0
  end
end

TestPort.load(["engine/profiles/essentials-v21/25_map_animations.rb"])
LOG = TestPort.capture { R36S.apply_fixes }
SpriteAnimation.prepend(R36S::MapAnimations::Cells)
AnimationSprite.prepend(R36S::MapAnimations::Blank)

# An animation whose frames show the patterns given, cell by cell (nil or -1:
# none), as RPG::Animation and its frames' cell data Tables do
Frame = Struct.new(:cell_data)
Animation = Struct.new(:frames, :position, :name, :animation_name, :animation_hue) do
  def frame_max
    frames.size
  end
end

class CellData
  def initialize(patterns)
    @patterns = patterns
  end

  def [](i, j)
    j == 0 ? @patterns[i] : 0
  end
end

def make_animation(*frames, position: 1, name: "Rustle")
  Animation.new(frames.map { |patterns| Frame.new(CellData.new(patterns)) }, position, name, name, 0)
end

# SpriteAnimation's forwarders as Essentials writes them, to a sprite whose
# x takes a scale, and RPG::Sprite#effect? as Essentials writes it
class Forwarding
  def initialize(sprite)
    @sprite = sprite
  end

  def x(*arg); @sprite.x(*arg); end
  def y(*arg); @sprite.y(*arg); end
  def viewport(*arg); @sprite.viewport(*arg); end
end

class FastForwarding < Forwarding
  prepend R36S::MapAnimations::Forwarders
end

class ScaledSprite < Sprite
  def x(scale = 1)
    @x * scale
  end
end

Playing = Struct.new(:effect?)

class Effects
  def initialize(animations)
    @animations = animations
  end

  def effect?
    @animations.each { |a| return true if a.effect? }
    return false
  end
end

class FastEffects < Effects
  prepend R36S::MapAnimations::Playing
end

class MapAnimationsFixTest < Minitest::Test
  def test_skipped_unless_the_classes_are_essentials_own
    assert_match(/map animations fix skipped: SpriteAnimation or AnimationSprite differs/, LOG)
  end

  def test_an_animation_needs_one_past_the_last_cell_it_shows
    assert_equal 1, R36S::MapAnimations.cells(make_animation([0], [0]))
    assert_equal 2, R36S::MapAnimations.cells(make_animation([nil, 3], [-1, 3]))
    assert_equal 4, R36S::MapAnimations.cells(make_animation([0], [-1, -1, -1, 7, -1]))
    assert_equal 1, R36S::MapAnimations.cells(make_animation([-1, nil]))
  end

  def test_a_sprite_for_each_cell_hidden_until_the_animation_shows_it
    rustle = make_animation([0], [0], [-1, 2])
    played = SpriteAnimation.new(RPG::Sprite.new(:viewport))
    played.animation(rustle, true, 1)
    sprites = played.instance_variable_get(:@_animation_sprites)
    assert_equal 2, sprites.size
    assert(sprites.all? { |s| s.bitmap.equal?(ANIMATION_BITMAPS["Rustle"]) && !s.visible && s.viewport == :viewport })
    assert played.cleared
    assert played.updated
    assert_equal 1, SpriteAnimation.class_variable_get(:@@_reference_count)[ANIMATION_BITMAPS["Rustle"]]
  end

  def test_a_screen_animation_already_playing_gets_no_sprites
    flash = make_animation([0], position: 3, name: "Flash")
    first = SpriteAnimation.new(RPG::Sprite.new)
    first.animation(flash, true)
    second = SpriteAnimation.new(RPG::Sprite.new)
    second.animation(flash, true)
    assert_equal 1, first.instance_variable_get(:@_animation_sprites).size
    assert_empty second.instance_variable_get(:@_animation_sprites)
    second.x = 5
  end

  def test_moving_moves_the_sprites_there_are
    sprite = RPG::Sprite.new
    sprite.x = 10
    played = SpriteAnimation.new(sprite)
    cells = [Sprite.new, Sprite.new]
    cells[1].x = 3
    played.instance_variable_set(:@_animation_sprites, cells)
    played.x = 14
    played.y = -2
    assert_equal [[4, -2], [7, -2]], cells.map { |s| [s.x, s.y] }
  end

  def test_one_blank_bitmap_that_its_dispose_leaves
    blank = R36S::MapAnimations.blank
    blank.dispose
    assert_same blank, R36S::MapAnimations.blank
    refute blank.disposed?
    blank.instance_variable_set(:@disposed, true)
    refute_same blank, R36S::MapAnimations.blank
  end

  def test_frames_skipped_unless_the_forwarders_are_essentials_own
    assert_match(/map animation frames fix skipped: SpriteAnimation or RPG::Sprite differs/, LOG)
  end

  def allocated
    before = GC.stat(:total_allocated_objects)
    yield
    GC.stat(:total_allocated_objects) - before
  end

  def test_the_forwarders_give_what_they_gave_without_making_arrays
    sprite = ScaledSprite.new(:viewport)
    sprite.x = 7
    sprite.y = -3
    plain = Forwarding.new(sprite)
    fast = FastForwarding.new(sprite)
    assert_equal [plain.x, plain.y, plain.viewport, plain.x(2)], [fast.x, fast.y, fast.viewport, fast.x(2)]
    assert_raises(ArgumentError) { fast.y(1) }
    reads = ->(forwarding) { -> { 10.times { forwarding.x + forwarding.y && forwarding.viewport } } }
    [plain, fast].each { |forwarding| 2.times { allocated(&reads.(forwarding)) } }
    assert_operator allocated(&reads.(plain)), :>=, 30
    assert_equal 0, allocated(&reads.(fast))
  end

  def test_playing_as_before_without_a_throw
    [[], [false], [true], [false, true], [true, false], [false, false]].each do |states|
      animations = states.map { |state| Playing.new(state) }
      assert_equal Effects.new(animations).effect?, FastEffects.new(animations).effect?, states.inspect
    end
    playing = FastEffects.new([Playing.new(false), Playing.new(true)])
    2.times { allocated { playing.effect? } }
    assert_equal 0, allocated { playing.effect? }
    assert_raises(NoMethodError) { FastEffects.new([nil]).effect? }
  end

  def test_an_animation_sprite_shows_the_blank_bitmap
    $data_animations = { 7 => :rustle }
    sprite = AnimationSprite.new(7, :map, 3, 4, :viewport, true, 1)
    assert_same R36S::MapAnimations.blank, sprite.bitmap
    assert_equal [], sprite.animations
    assert_equal :viewport, sprite.viewport
    assert_equal [3, 4], sprite.coords
    assert_equal :map, sprite.instance_variable_get(:@map)
    assert sprite.tinted
    assert_equal [:rustle, true, 1], sprite.played
  end
end
