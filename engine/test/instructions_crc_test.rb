require "helper"

TestPort.load

# The same method, with a block and a rescue clause (whose code Ruby lists
# apart, with its own file and line), in classes compiled from different
# files and lines; and once changed.
SOURCE = <<~RUBY
  def update(tiles)
    tiles.each { |tile| tile.x += 1 }
    @frames += 1
  rescue NoMethodError
    nil
  end
RUBY
class First; end
class Moved; end
class Changed; end
First.class_eval(SOURCE, "first.rb", 1)
Moved.class_eval(("\n" * 40) + SOURCE, "moved.rb", 100)
Changed.class_eval(SOURCE.sub("+= 1", "+= 2"), "first.rb", 1)

module Wrapper
  def update(tiles)
    super
  end
end

class InstructionsCrcTest < Minitest::Test
  def test_the_same_source_gives_the_same_checksum_wherever_it_is
    assert_kind_of Integer, R36S.instructions_crc(First, :update)
    assert_equal R36S.instructions_crc(First, :update), R36S.instructions_crc(Moved, :update)
  end

  def test_changed_source_changes_the_checksum
    refute_equal R36S.instructions_crc(First, :update), R36S.instructions_crc(Changed, :update)
  end

  def test_looks_beneath_prepended_modules
    expected = R36S.instructions_crc(Moved, :update)
    Moved.prepend(Wrapper)
    assert_equal expected, R36S.instructions_crc(Moved, :update)
  end

  def test_nil_without_a_ruby_method_of_its_own
    assert_nil R36S.instructions_crc(First, :missing)
    assert_nil R36S.instructions_crc(Class.new(First), :update)
    assert_nil R36S.instructions_crc(String, :length)
  end
end
