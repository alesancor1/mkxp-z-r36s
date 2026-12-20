require "helper"

# Stand-ins for Essentials v21's validate and GameData mixins, working as
# theirs do. They aren't Essentials' own (their fingerprints differ), so the
# fix must stand down; its parts are then tried on them, against the
# stand-ins' own lookups.
module Kernel
  VALIDATED = []

  private

  def validate(value_pairs)
    VALIDATED << value_pairs.keys.first
    value_pairs.each do |value, classes|
      raise ArgumentError, "invalid #{value.inspect}" unless classes.any? { |klass| value.is_a?(klass) }
    end
    nil
  end
end

module GameData
  module ClassMethods
    def exists?(other)
      return false if other.nil?
      validate other => [Symbol, self, String, Integer]
      other = other.id if other.is_a?(self)
      other = other.to_sym if other.is_a?(String)
      !self::DATA[other].nil?
    end

    def get(other)
      validate other => [Symbol, self, String, Integer]
      return other if other.is_a?(self)
      other = other.to_sym if other.is_a?(String)
      raise "Unknown ID #{other}." unless self::DATA.has_key?(other)
      self::DATA[other]
    end

    def try_get(other)
      return nil if other.nil?
      validate other => [Symbol, self, String, Integer]
      return other if other.is_a?(self)
      other = other.to_sym if other.is_a?(String)
      self::DATA.has_key?(other) ? self::DATA[other] : nil
    end
  end

  module ClassMethodsSymbols
    def exists?(other)
      return false if other.nil?
      validate other => [Symbol, self, String]
      other = other.id if other.is_a?(self)
      other = other.to_sym if other.is_a?(String)
      !self::DATA[other].nil?
    end

    def get(other)
      validate other => [Symbol, self, String]
      return other if other.is_a?(self)
      other = other.to_sym if other.is_a?(String)
      raise "Unknown ID #{other}." unless self::DATA.has_key?(other)
      self::DATA[other]
    end

    def try_get(other)
      return nil if other.nil?
      validate other => [Symbol, self, String]
      return other if other.is_a?(self)
      other = other.to_sym if other.is_a?(String)
      self::DATA.has_key?(other) ? self::DATA[other] : nil
    end
  end

  module ClassMethodsIDNumbers
    def exists?(other)
      return false if other.nil?
      validate other => [self, Integer]
      other = other.id if other.is_a?(self)
      !self::DATA[other].nil?
    end

    def get(other)
      validate other => [self, Integer]
      return other if other.is_a?(self)
      raise "Unknown ID #{other}." unless self::DATA.has_key?(other)
      self::DATA[other]
    end

    def try_get(other)
      return nil if other.nil?
      validate other => [self, Integer]
      return other if other.is_a?(self)
      self::DATA.has_key?(other) ? self::DATA[other] : nil
    end
  end

  # Data of each kind, each entry known as Essentials registers it
  Entry = Struct.new(:id, :id_number)

  class Species < Entry
    DATA = {}
    extend ClassMethods
  end

  class Habitat < Entry
    DATA = {}
    extend ClassMethodsSymbols
  end

  class MapMetadata < Entry
    DATA = {}
    extend ClassMethodsIDNumbers
  end

  class TerrainTag < Entry
    DATA = {}
    extend ClassMethods

    def self.try_get(other)
      return get(:None) if other.nil?
      validate other => [Symbol, self, String, Integer]
      return other if other.is_a?(self)
      other = other.to_sym if other.is_a?(String)
      self::DATA.has_key?(other) ? self::DATA[other] : get(:None)
    end
  end

  [[Species, :PIKACHU, 25], [Species, :EEVEE, 133], [TerrainTag, :None, 0], [TerrainTag, :Grass, 2]].each do |klass, id, number|
    klass::DATA[id] = klass::DATA[number] = klass.new(id, number)
  end
  Habitat::DATA[:Forest] = Habitat.new(:Forest, nil)
  MapMetadata::DATA[4] = MapMetadata.new(4, 4)
end

TestPort.load(["engine/profiles/essentials-v21/20_validate.rb", "engine/profiles/essentials-v21/21_data_lookups.rb"])
LOG = TestPort.capture { R36S.apply_fixes }

class DataLookupsFixTest < Minitest::Test
  # Every kind of argument the lookups get, wrong ones included
  ARGUMENTS = [:PIKACHU, :MISSINGNO, 25, 133, 0, 2, 999, -1, "EEVEE", "MISSINGNO", nil, 2.0, [], :Forest, :Grass,
               :None, 4, 5, GameData::Species::DATA[:PIKACHU], GameData::TerrainTag::DATA[:Grass]].freeze
  KINDS = [[GameData::Species, GameData::ClassMethods, R36S::DataLookups::SymbolsAndNumbers],
           [GameData::Habitat, GameData::ClassMethodsSymbols, R36S::DataLookups::Symbols],
           [GameData::MapMetadata, GameData::ClassMethodsIDNumbers, R36S::DataLookups::Numbers]].freeze

  # What each lookup gives (or raises) for each argument, and which
  # arguments validate checked
  def outcomes(klass)
    ARGUMENTS.flat_map do |argument|
      %i[exists? get try_get].map do |meth|
        Kernel::VALIDATED.clear
        result = begin
          klass.public_send(meth, argument)
        rescue StandardError => e
          [e.class, e.message]
        end
        [meth, argument, result, Kernel::VALIDATED.dup]
      end
    end
  end

  def test_skipped_unless_the_lookups_are_essentials_own
    assert_match(/data lookups fix skipped: GameData's lookups or Kernel#validate differ/, LOG)
  end

  def test_each_lookup_gives_what_it_gave_and_skips_only_validate
    KINDS.each do |klass, mixin, fast|
      before = outcomes(klass)
      mixin.prepend(fast)
      after = outcomes(klass)
      assert_equal before.size, after.size
      before.zip(after).each do |(meth, argument, result, validated), (_, _, fast_result, fast_validated)|
        assert_equal [meth, argument, result], [meth, argument, fast_result], klass.name
        assert(fast_validated.empty? || fast_validated == validated, "#{klass}.#{meth}(#{argument.inspect})")
      end
      skipped = before.zip(after).select { |(*, validated), (*, fast_validated)| validated.any? && fast_validated.empty? }
      refute_empty skipped, "#{klass}: no lookup went straight to the data"
    end
  end

  def test_the_terrain_tags_unknown_tag_is_none_as_before
    before = ARGUMENTS.map { |argument| GameData::TerrainTag.try_get(argument) rescue $!.class }
    GameData::TerrainTag.singleton_class.prepend(R36S::DataLookups::TerrainTags)
    Kernel::VALIDATED.clear
    assert_same GameData::TerrainTag::DATA[2], GameData::TerrainTag.try_get(2)
    assert_same GameData::TerrainTag::DATA[:None], GameData::TerrainTag.try_get(17)
    assert_empty Kernel::VALIDATED
    assert_equal before, ARGUMENTS.map { |argument| GameData::TerrainTag.try_get(argument) rescue $!.class }
  end
end
