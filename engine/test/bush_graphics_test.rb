require "helper"

# Stand-ins: Essentials v21.1's bitmap cache (BitmapWrapper's counting,
# RPG::Cache.load_bitmap and retain), AnimatedBitmap and GifBitmap for still
# graphics, BushBitmap, and a Sprite_Character with the hotfixes' refresh
# and the bush part of its update. A bitmap records its pixels as text: the
# file it was read from, or a bush copy of another. They aren't the game's
# (their fingerprints differ), so the fix must stand down; it is then tried
# on them, against the same steps without it.
class Bitmap
  attr_reader :pixels

  class << self
    attr_accessor :reads, :made, :all
  end

  def self.reset
    self.reads = 0
    self.made = 0
    self.all = []
  end
  reset

  def initialize(pixels)
    @pixels = pixels
    Bitmap.made += 1
    Bitmap.all << self
  end

  def dispose
    @disposed = true
  end

  def disposed?
    @disposed == true
  end

  def animated?
    false
  end
end

class BitmapWrapper < Bitmap
  attr_accessor :never_dispose
  attr_reader :refcount

  def initialize(path)
    super("file #{path}")
    Bitmap.reads += 1
    @refcount = 1
  end

  def dispose
    return if disposed?
    @refcount -= 1
    super if @refcount <= 0 && !never_dispose
  end

  def addRef
    @refcount += 1
  end
end

module RPG
  module Cache
    @cache = {}

    def self.clear
      @cache = {}
    end

    def self.fromCache(path)
      obj = @cache[path]
      obj && !obj.disposed? ? obj : nil
    end

    def self.load_bitmap(folder, name)
      path = folder + name
      ret = fromCache(path)
      if ret
        ret.addRef
      else
        ret = @cache[path] = BitmapWrapper.new(path)
      end
      ret
    end

    def self.retain(folder, name)
      fromCache(folder + name)&.never_dispose = true
    end
  end
end

class GifBitmap
  attr_reader :bitmap

  def initialize(dir, name)
    @bitmap = RPG::Cache.load_bitmap(dir, name)
  end

  def dispose
    return if @disposed
    @bitmap.dispose
    @disposed = true
  end

  def disposed?
    @disposed == true
  end

  def length
    1
  end

  def currentIndex
    0
  end
end

class AnimatedBitmap
  def initialize(file)
    dir, _, name = file.rpartition("/")
    @bitmap = GifBitmap.new("#{dir}/", name)
  end

  def bitmap
    @bitmap.bitmap
  end

  def length
    @bitmap.length
  end

  def currentIndex
    @bitmap.currentIndex
  end

  def disposed?
    @bitmap.disposed?
  end

  def dispose
    @bitmap.dispose
  end
end

class BushBitmap
  def initialize(bitmap, depth)
    @bitmaps = []
    @bitmap = bitmap
    @depth = depth
  end

  def dispose
    @bitmaps.each { |b| b&.dispose }
  end

  def bitmap
    @bitmaps[@bitmap.currentIndex] ||= Bitmap.new("#{@bitmap.bitmap.pixels}, feet see-through below #{@depth}")
  end
end

Character = Struct.new(:character_name, :bush_depth, :player, :tile_id, :character_hue)

class Sprite_Character
  attr_reader :bitmap

  def initialize(character)
    @character = character
    @oldbushdepth = 0
    update
  end

  def refresh_graphic
    return if @tile_id == @character.tile_id && @character_name == @character.character_name &&
              @character_hue == @character.character_hue && @oldbushdepth == @character.bush_depth
    @tile_id = @character.tile_id
    @character_name = @character.character_name
    @character_hue = @character.character_hue
    @oldbushdepth = @character.bush_depth
    @charbitmap&.dispose
    @charbitmap = nil
    @bushbitmap&.dispose
    @bushbitmap = nil
    return if @character_name == ""
    @charbitmap = AnimatedBitmap.new("Graphics/Characters/" + @character_name)
    RPG::Cache.retain("Graphics/Characters/", @character_name) if @character.player
  end

  def update
    refresh_graphic
    return @bitmap = nil if !@charbitmap
    depth = @character.bush_depth
    if depth == 0
      @bitmap = @charbitmap.bitmap
    else
      @bushbitmap = BushBitmap.new(@charbitmap, depth) if !@bushbitmap
      @bitmap = @bushbitmap.bitmap
    end
  end

  def dispose
    @bushbitmap&.dispose
    @bushbitmap = nil
    @charbitmap&.dispose
    @charbitmap = nil
  end
end

# Steps of a player (its graphics kept for good), a following Pokémon and a
# trainer with the follower's graphic, in and out of tall grass (bush depth
# 12, deep grass 32): [graphic, depth] for each, a frame each. The trainer's
# sprite is disposed on frame 15, the others' at the end.
PLAYER = [["boy", 0], ["boy", 12], ["boy", 12], ["boy", 0], ["boy", 12], ["boy_run", 12], ["boy", 12],
          ["boy_run", 12], ["boy_run", 0], ["boy_run", 12], ["boy_run", 32], ["boy_run", 12], ["boy", 0],
          ["boy", 12], ["boy_bike", 0], ["boy_bike", 12], ["boy_run", 12], ["boy", 12], ["", 12], ["boy", 12]].freeze
FOLLOWER = [["pikachu", 0], ["pikachu", 12], ["pikachu", 0], ["pikachu", 12], ["pikachu", 12], ["pikachu", 0],
            ["pikachu", 12], ["pikachu", 32], ["pikachu", 12], ["raichu", 12], ["raichu", 0], ["raichu", 12],
            ["pikachu", 12], ["pikachu", 0], ["pikachu", 12], ["pikachu", 0], ["", 0], ["pikachu", 12],
            ["pikachu", 0], ["pikachu", 12]].freeze
TRAINER = ([["pikachu", 12], ["pikachu", 0]] * 8).freeze

# What each sprite shows on each frame, and the files read, bitmaps made
# and bitmaps left undisposed once the sprites are
def play
  Bitmap.reset
  RPG::Cache.clear
  characters = [Character.new("boy", 0, true), Character.new("pikachu", 0, false), Character.new("pikachu", 12, false)]
  sprites = characters.map { |c| Sprite_Character.new(c) }
  shown = PLAYER.each_index.map do |frame|
    [PLAYER, FOLLOWER, TRAINER].zip(characters, sprites).map do |steps, character, sprite|
      next nil if frame >= steps.size
      if frame == 15 && steps.equal?(TRAINER)
        sprite.dispose
        next nil
      end
      character.character_name, character.bush_depth = steps[frame]
      sprite.update
      raise "frame #{frame}: shows a disposed bitmap" if sprite.bitmap&.disposed?
      sprite.bitmap&.pixels
    end
  end
  sprites.each(&:dispose)
  left = Bitmap.all.reject { |b| b.disposed? || (b.is_a?(BitmapWrapper) && b.never_dispose) }
  { shown: shown, reads: Bitmap.reads, made: Bitmap.made, left: left.map(&:pixels) }
end

WITHOUT = play
TestPort.load(["engine/profiles/essentials-v21/27_bush_graphics.rb"])
LOG = TestPort.capture { R36S.apply_fixes }
Sprite_Character.prepend(R36S::BushGraphics::Kept)
WITH = play

class BushGraphicsFixTest < Minitest::Test
  def test_skipped_unless_the_sprites_and_the_cache_are_essentials
    assert_match(/bush graphics fix skipped/, LOG)
  end

  def test_the_same_pixels_on_every_frame
    assert_equal WITHOUT[:shown], WITH[:shown]
  end

  def test_fewer_files_read_and_bush_bitmaps_made
    assert_operator WITH[:reads], :<, WITHOUT[:reads]
    assert_operator WITH[:made], :<, WITHOUT[:made]
  end

  def test_nothing_left_undisposed
    assert_empty WITHOUT[:left]
    assert_empty WITH[:left]
  end
end
