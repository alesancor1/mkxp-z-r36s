# When a character steps into tall grass or out of it, its sprite refreshes
# the character's graphic: it disposes the character's bitmap and loads it
# again, and on each step into the grass makes a bush bitmap, a copy of the
# graphic with the feet see-through (a new texture and a dozen copies onto
# it), as it does when the graphic changes in the grass (the player starts
# or stops running). The bitmap cache counts the users of each bitmap, and
# the sprite was the only user of most characters' (the player's are kept
# for good): disposing it freed it, so loading it again read and decoded
# the file from the SD card, the following Pokémon's on every step into the
# grass or out of it. Now the sprite holds on to its bitmap while it
# refreshes, so that the cache gives the same one back, and keeps the last
# few bush bitmaps it stopped showing, while their graphics are loaded, to
# show one again when the character is in the grass with that graphic
# again. The pixels are the same, without the loads.
module R36S
  module BushGraphics
    # Essentials v21.1's methods the fix relies on, as instructions_crc sees
    # them: Sprite_Character#refresh_graphic (as v21.1 has it, and as its
    # hotfixes plugin does), BushBitmap#bitmap and #dispose, BitmapWrapper's
    # counting and RPG::Cache's loading
    REFRESH = [0xffd9d9be, 0xeb169134].freeze
    STOCK = { [:BushBitmap, :bitmap] => 0xbb082e72, [:BushBitmap, :dispose] => 0x128bb150,
              [:BitmapWrapper, :dispose] => 0x511e6f35, [:BitmapWrapper, :addRef] => 0x0917dede }.freeze
    CACHE = { load_bitmap: 0xe7827356, fromCache: 0x812bfc71 }.freeze

    def self.stock?
      return false unless defined?(Sprite_Character) && defined?(BushBitmap) && defined?(BitmapWrapper) &&
                          defined?(AnimatedBitmap) && defined?(RPG::Cache)
      REFRESH.include?(R36S.instructions_crc(Sprite_Character, :refresh_graphic)) &&
        STOCK.all? { |(name, meth), crc| R36S.instructions_crc(Object.const_get(name), meth) == crc } &&
        CACHE.all? { |meth, crc| R36S.instructions_crc(RPG::Cache.singleton_class, meth) == crc }
    end

    # The cached, still bitmap a graphic shows, or nil
    def self.still(graphic)
      return nil unless graphic.is_a?(AnimatedBitmap) && !graphic.disposed?
      bitmap = graphic.bitmap
      return nil unless bitmap.is_a?(BitmapWrapper) && !bitmap.disposed? && graphic.length == 1
      return nil if bitmap.respond_to?(:animated?) && bitmap.animated?
      bitmap
    end

    # Bush bitmaps a sprite keeps
    KEPT = 4

    module Kept
      def refresh_graphic
        c = @character
        return super if !c || (@oldbushdepth == c.bush_depth && !@bushbitmap)
        return super if @tile_id == c.tile_id && @character_name == c.character_name &&
                        @character_hue == c.character_hue && @oldbushdepth == c.bush_depth
        held = BushGraphics.still(@charbitmap)
        held&.addRef
        shown = @bushbitmap
        depth = @oldbushdepth
        @bushbitmap = nil
        begin
          super
        rescue Exception
          shown&.dispose
          raise
        ensure
          held&.dispose
        end
        r36s_keep_bush(shown, held, depth)
      end

      def dispose
        @r36s_bushes&.each { |_source, _depth, bush| bush.dispose }
        @r36s_bushes = nil
        super
      end

      private

      # Keeps the bush bitmap the sprite showed, made from source for depth,
      # and shows a kept one again if it was made from the graphic the
      # sprite has now, for its depth. A kept one goes when its graphic is
      # disposed, or when the sprite keeps KEPT newer ones.
      def r36s_keep_bush(shown, source, depth)
        bushes = (@r36s_bushes ||= [])
        if shown && source && !source.disposed?
          bushes.unshift([source, depth, shown])
        elsif shown
          shown.dispose
        end
        bushes.reject! do |from, _depth, bush|
          next false unless from.disposed?
          bush.dispose
          true
        end
        bushes.pop[2].dispose while bushes.size > KEPT
        now = BushGraphics.still(@charbitmap)
        again = now && bushes.index { |from, kept_depth, _bush| from.equal?(now) && kept_depth == @oldbushdepth }
        @bushbitmap = bushes.delete_at(again)[2] if again
      end
    end
  end
end

if R36S::BushGraphics.stock?
  Sprite_Character.prepend(R36S::BushGraphics::Kept)
  R36S.log("bush graphics fix applied")
else
  R36S.log("bush graphics fix skipped: Sprite_Character, BushBitmap or the bitmap cache differs from Essentials v21.1")
end
