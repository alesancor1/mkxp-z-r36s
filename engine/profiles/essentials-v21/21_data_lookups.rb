# Pokémon Essentials looks its data up (GameData's get, try_get and exists?:
# a tile's terrain tag, a map's metadata, a species) hundreds of times a map
# frame, and each lookup first put its argument in a new hash with an array
# of the classes it may be, for Kernel#validate to check. Now a symbol or a
# number, which validate always lets through and the lookups then use as they
# are, goes straight to the data; any other argument goes the game's way,
# checks and errors included. Every lookup gives what it gave.
module R36S
  module DataLookups
    # Essentials v21.1's methods, as instructions_crc sees them without their
    # strings (games translate the messages): the mixins' and the terrain
    # tags' own try_get
    STOCK = {
      [:ClassMethods, :exists?] => 0x8f1a1e64, [:ClassMethods, :get] => 0x921b96fa,
      [:ClassMethods, :try_get] => 0xc29436b6, [:ClassMethodsSymbols, :exists?] => 0xd1fb91e2,
      [:ClassMethodsSymbols, :get] => 0x3b49c733, [:ClassMethodsSymbols, :try_get] => 0x00ca8588,
      [:ClassMethodsIDNumbers, :exists?] => 0x06f3d5c4, [:ClassMethodsIDNumbers, :get] => 0x9bd87f42,
      [:ClassMethodsIDNumbers, :try_get] => 0x94e841e2
    }.freeze
    TERRAIN_TAG = 0xc9636e48

    # The lookups for an argument they take as it is: the data's entry for
    # it, as the game's lookup gives it once validate has let it through.
    # For data known by a symbol or a number
    module SymbolsAndNumbers
      def exists?(other)
        return !self::DATA[other].nil? if other.is_a?(Symbol) || other.is_a?(Integer)
        super
      end

      def get(other)
        return self::DATA[other] if (other.is_a?(Symbol) || other.is_a?(Integer)) && self::DATA.has_key?(other)
        super   # raises as the game does
      end

      def try_get(other)
        return (self::DATA.has_key?(other) ? self::DATA[other] : nil) if other.is_a?(Symbol) || other.is_a?(Integer)
        super
      end
    end

    # For data known by a symbol
    module Symbols
      def exists?(other)
        return !self::DATA[other].nil? if other.is_a?(Symbol)
        super
      end

      def get(other)
        return self::DATA[other] if other.is_a?(Symbol) && self::DATA.has_key?(other)
        super
      end

      def try_get(other)
        return (self::DATA.has_key?(other) ? self::DATA[other] : nil) if other.is_a?(Symbol)
        super
      end
    end

    # For data known by a number
    module Numbers
      def exists?(other)
        return !self::DATA[other].nil? if other.is_a?(Integer)
        super
      end

      def get(other)
        return self::DATA[other] if other.is_a?(Integer) && self::DATA.has_key?(other)
        super
      end

      def try_get(other)
        return (self::DATA.has_key?(other) ? self::DATA[other] : nil) if other.is_a?(Integer)
        super
      end
    end

    # GameData::TerrainTag.try_get, which gives the :None tag for one it
    # doesn't know
    module TerrainTags
      def try_get(other)
        return (self::DATA.has_key?(other) ? self::DATA[other] : get(:None)) if other.is_a?(Symbol) || other.is_a?(Integer)
        super
      end
    end

    # Whether the lookups and validate are Essentials v21.1's (validate maybe
    # with its own fix in front)
    def self.stock?
      defined?(GameData::ClassMethods) && defined?(GameData::ClassMethodsSymbols) &&
        defined?(GameData::ClassMethodsIDNumbers) && defined?(R36S::FastValidate) &&
        R36S.instructions_crc(Kernel, :validate, strings: false) == R36S::FastValidate::STOCK &&
        STOCK.all? { |(mixin, meth), crc| R36S.instructions_crc(GameData.const_get(mixin), meth, strings: false) == crc }
    end
  end
end

if R36S::DataLookups.stock?
  GameData::ClassMethods.prepend(R36S::DataLookups::SymbolsAndNumbers)
  GameData::ClassMethodsSymbols.prepend(R36S::DataLookups::Symbols)
  GameData::ClassMethodsIDNumbers.prepend(R36S::DataLookups::Numbers)
  if defined?(GameData::TerrainTag) &&
     R36S.instructions_crc(GameData::TerrainTag.singleton_class, :try_get, strings: false) == R36S::DataLookups::TERRAIN_TAG
    GameData::TerrainTag.singleton_class.prepend(R36S::DataLookups::TerrainTags)
  end
  R36S.log("data lookups fix applied")
else
  R36S.log("data lookups fix skipped: GameData's lookups or Kernel#validate differ from Essentials v21.1")
end
