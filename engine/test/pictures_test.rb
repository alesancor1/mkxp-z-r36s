require "helper"

# Stand-ins for Essentials v21's pictures and their sprites, working as
# theirs do where the fix stops early. They aren't Essentials' own (their
# fingerprints differ), so the fix must stand down; its parts are then tried
# on them.
class IconSprite
  attr_reader :file, :updates

  def initialize(*)
    @updates = 0
  end

  def setBitmap(file)
    @file = file
  end

  def update
    @updates += 1
  end

  def dispose
    @disposed = true
  end

  def disposed?
    @disposed
  end
end

class Sprite_Picture
  attr_reader :sprite

  def initialize(viewport, picture)
    @viewport = viewport
    @picture = picture
    @sprite = nil
    update
  end

  def update
    @sprite&.update
    if @picture_name != @picture.name
      @picture_name = @picture.name
      if @picture_name != ""
        @sprite = IconSprite.new(0, 0, @viewport) if !@sprite
        @sprite.setBitmap("Graphics/Pictures/" + @picture_name)
      end
    end
    if @picture_name == ""
      if @sprite
        @sprite&.dispose
        @sprite = nil
      end
      return
    end
    @sprite.visible = true
  end
end

class Game_Picture
  attr_accessor :name
  attr_reader :moves

  def initialize
    @name = ""
    @moves = 0
  end

  def update
    return if @name == ""
    @moves += 1
  end
end

TestPort.load(["engine/profiles/essentials-v21/26_pictures.rb"])
LOG = TestPort.capture { R36S.apply_fixes }
Sprite_Picture.prepend(R36S::Pictures::EmptySprite)
Game_Picture.prepend(R36S::Pictures::EmptyPicture)

class IconSprite
  attr_accessor :visible
end

class PicturesFixTest < Minitest::Test
  def allocated
    before = GC.stat(:total_allocated_objects)
    yield
    GC.stat(:total_allocated_objects) - before
  end

  def test_skipped_unless_the_pictures_are_essentials_own
    assert_match(/pictures fix skipped: Sprite_Picture or Game_Picture differs/, LOG)
  end

  def test_no_picture_makes_nothing
    picture = Game_Picture.new
    sprite = Sprite_Picture.new(nil, picture)
    updates = -> { 100.times { sprite.update; picture.update } }
    allocated(&updates)   # Ruby makes its method caches on the first calls
    assert_equal 0, allocated(&updates)
    assert_nil sprite.sprite
    assert_equal 0, picture.moves
  end

  def test_a_picture_shown_kept_and_erased_as_before
    picture = Game_Picture.new
    sprite = Sprite_Picture.new(nil, picture)
    picture.name = "Mapa"
    sprite.update
    picture.update
    shown = sprite.sprite
    assert_equal "Graphics/Pictures/Mapa", shown.file
    assert shown.visible
    assert_equal 1, picture.moves
    sprite.update
    assert_equal 1, shown.updates
    picture.name = ""
    sprite.update
    picture.update
    assert shown.disposed?
    assert_nil sprite.sprite
    assert_equal 1, picture.moves
  end
end
