# Pokémon Essentials updates the screen's 100 picture sprites and the map's
# 50 pictures on every map frame, and each found it had no picture by
# comparing its name with a new empty string, even though games rarely show
# one: 150 strings a frame, made to be thrown away. Now an update with no
# picture to show, and none shown, stops at a comparison with one empty
# string kept for good, as the game's stopped at its own.
module R36S
  module Pictures
    # Essentials v21.1's methods, as instructions_crc sees them
    STOCK = { Sprite_Picture: 0x955cb9a9, Game_Picture: 0x812bca66 }.freeze
    NONE = "".freeze

    # Sprite_Picture#update, which with no sprite made and a picture still
    # without a name finds nothing to do
    module EmptySprite
      def update
        return if @sprite.nil? && @picture_name == NONE && @picture.name == NONE
        super
      end
    end

    # Game_Picture#update, whose first line returns for a picture with no name
    module EmptyPicture
      def update
        return if @name == NONE
        super
      end
    end
  end
end

if R36S::Pictures::STOCK.all? { |name, crc|
     Object.const_defined?(name) && R36S.instructions_crc(Object.const_get(name), :update) == crc
   }
  Sprite_Picture.prepend(R36S::Pictures::EmptySprite)
  Game_Picture.prepend(R36S::Pictures::EmptyPicture)
  R36S.log("pictures fix applied")
else
  R36S.log("pictures fix skipped: Sprite_Picture or Game_Picture differs from Essentials v21.1")
end
