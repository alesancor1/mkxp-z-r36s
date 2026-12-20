# Pokémon Essentials plays each map animation (grass rustling under a
# character's feet, the dust of a jump, an exclamation mark) with 16 sprites,
# one for each cell an animation can have, and a blank 1x1 bitmap of its own,
# and on every frame moves or hides each of the 16. Animations use a few
# cells, grass rustling one: each step in tall grass made 16 sprites and a
# bitmap, and running through it moved and hid hundreds of sprites a frame.
# Now an animation gets a sprite for each cell its frames use, and all share
# one blank bitmap, kept for good. The sprites left out were never shown:
# animations look the same.
#
# Each frame, an animation also placed its sprites by asking the sprite it
# plays on for its place through SpriteAnimation's forwarding methods, each
# of which made an array of its arguments (none) on every call, and the
# sprite checked whether its animation was still playing by leaving a loop
# with a throw, which made an object too: a dozen objects a frame for each
# rustle of grass. Now the forwarders make none, and the check gives its
# answer without a throw; both give what they gave.
module R36S
  module MapAnimations
    # Essentials v21.1's methods, as instructions_crc sees them
    STOCK = { [:SpriteAnimation, :animation] => 0x3eae5f22, [:SpriteAnimation, :x=] => 0xb8c86dae,
              [:SpriteAnimation, :y=] => 0x4fe9dbcd, [:AnimationSprite, :initialize] => 0xb679daa7 }.freeze

    # The sprites an animation needs: one past the last cell its frames use,
    # and at least one
    def self.cells(animation)
      @cells ||= {}.compare_by_identity
      @cells[animation] ||= begin
        last = 0
        animation.frames.each do |frame|
          data = frame.cell_data
          16.times do |i|
            pattern = data[i, 0]
            last = i if i > last && pattern && pattern != -1
          end
        end
        last + 1
      end
    end

    # The bitmap of every animation sprite, 1x1 and blank like the ones they
    # made, which its dispose leaves alone
    def self.blank
      @blank = nil if @blank&.disposed?
      @blank ||= BitmapWrapper.new(1, 1).tap { |bitmap| bitmap.never_dispose = true }
    end

    # SpriteAnimation#animation, with a sprite per cell used instead of 16;
    # x= and y= move the sprites there are
    module Cells
      def animation(animation, hit, height = 3)
        dispose_animation
        @_animation = animation
        return if @_animation.nil?
        @_animation_hit      = hit
        @_animation_height   = height
        @_animation_duration = @_animation.frame_max
        @_animation_index    = -1
        fps = @_animation.name[/\[\s*(\d+?)\s*\]\s*$/] ? $~[1].to_i : 20
        @_animation_time_per_frame = 1.0 / fps
        @_animation_timer_start = System.uptime
        bitmap = pbGetAnimation(@_animation.animation_name, @_animation.animation_hue)
        references = SpriteAnimation.class_variable_get(:@@_reference_count)
        references[bitmap] = references.include?(bitmap) ? references[bitmap] + 1 : 1
        @_animation_sprites = []
        playing = SpriteAnimation.class_variable_get(:@@_animations)
        if @_animation.position != 3 || !playing.include?(animation)
          MapAnimations.cells(animation).times do
            sprite = ::Sprite.new(self.viewport)
            sprite.bitmap = bitmap
            sprite.visible = false
            @_animation_sprites.push(sprite)
          end
          playing.push(animation) unless playing.include?(animation)
        end
        update_animation
      end

      def x=(x)
        sx = x - self.x
        return if sx == 0
        @_animation_sprites&.each { |sprite| sprite.x += sx }
        @_loop_animation_sprites&.each { |sprite| sprite.x += sx }
      end

      def y=(y)
        sy = y - self.y
        return if sy == 0
        @_animation_sprites&.each { |sprite| sprite.y += sy }
        @_loop_animation_sprites&.each { |sprite| sprite.y += sy }
      end
    end

    # SpriteAnimation's forwarders to the sprite it plays on, and
    # RPG::Sprite#effect?, as instructions_crc sees them
    FORWARDERS = { x: 0xe3305cef, y: 0xb1880df7, ox: 0x9fb57d48, oy: 0xf8b9d033, viewport: 0x619f6f36,
                   src_rect: 0x4ba78a23, opacity: 0xa0def773, tone: 0x06d4e456 }.freeze
    EFFECT = 0x84412389

    # The forwarders, which pass on the arguments they get: none, all the
    # game's calls, without making an array of them
    module Forwarders
      NONE = Object.new.freeze

      FORWARDERS.each_key do |name|
        module_eval(<<~RUBY, __FILE__, __LINE__ + 1)
          def #{name}(argument = NONE)
            NONE.equal?(argument) ? @sprite.#{name} : @sprite.#{name}(argument)
          end
        RUBY
      end
    end

    # RPG::Sprite#effect?: whether one of the sprite's animations is playing
    module Playing
      def effect?
        @animations.any?(&:effect?)
      end
    end

    # AnimationSprite#initialize, with the shared blank bitmap
    module Blank
      def initialize(anim_id, map, tile_x, tile_y, viewport = nil, tinting = false, height = 3)
        RPG::Sprite.instance_method(:initialize).bind_call(self, viewport)
        @tileX = tile_x
        @tileY = tile_y
        self.bitmap = MapAnimations.blank
        @map = map
        setCoords
        pbDayNightTint(self) if tinting
        animation($data_animations[anim_id], true, height)
      end
    end
  end
end

if defined?(SpriteAnimation) && defined?(AnimationSprite) && defined?(RPG::Sprite) &&
   defined?(BitmapWrapper) && BitmapWrapper.method_defined?(:never_dispose=) &&
   R36S::MapAnimations::STOCK.all? { |(name, meth), crc|
     klass = Object.const_get(name)
     klass.instance_method(meth).owner == klass && R36S.instructions_crc(klass, meth) == crc
   }
  SpriteAnimation.prepend(R36S::MapAnimations::Cells)
  AnimationSprite.prepend(R36S::MapAnimations::Blank)
  R36S.log("map animations fix applied")
else
  R36S.log("map animations fix skipped: SpriteAnimation or AnimationSprite differs from Essentials v21.1")
end

if defined?(SpriteAnimation) && defined?(RPG::Sprite) &&
   R36S::MapAnimations::FORWARDERS.all? { |name, crc| R36S.instructions_crc(SpriteAnimation, name) == crc } &&
   R36S.instructions_crc(RPG::Sprite, :effect?) == R36S::MapAnimations::EFFECT
  SpriteAnimation.prepend(R36S::MapAnimations::Forwarders)
  RPG::Sprite.prepend(R36S::MapAnimations::Playing)
  R36S.log("map animation frames fix applied")
else
  R36S.log("map animation frames fix skipped: SpriteAnimation or RPG::Sprite differs from Essentials v21.1")
end
