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
class Translated; end
First.class_eval(SOURCE, "first.rb", 1)
Moved.class_eval(("\n" * 40) + SOURCE, "moved.rb", 100)
Changed.class_eval(SOURCE.sub("+= 1", "+= 2"), "first.rb", 1)
MESSAGE = <<~RUBY
  def check(value)
    raise ArgumentError, "Expected \\"\#{value}\\" to be big" if value < 10
  end
RUBY
First.class_eval(MESSAGE, "first.rb", 20)
Translated.class_eval(MESSAGE.sub("Expected", "Se esperaba").sub("to be big", "grande"), "translated.rb", 1)
Changed.class_eval(MESSAGE.sub("< 10", "< 20"), "first.rb", 20)

module Wrapper
  def update(tiles)
    super
  end
end

class Greeter
  def greet = :hello
end

class Polite < Greeter
  def greet
    super
  end
end

# Event handlers: the same block from two files, one changed, and a proc
# with no Ruby instructions
HANDLER = "proc { |event| event.x += 1 if event.moving? }"
FIRST_HANDLER = eval(HANDLER, binding, "first.rb", 1)
MOVED_HANDLER = eval(("\n" * 9) + HANDLER, binding, "moved.rb", 1)
CHANGED_HANDLER = eval(HANDLER.sub("+= 1", "+= 2"), binding, "first.rb", 1)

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

  def test_a_super_call_gives_the_same_checksum_before_and_after_it_runs
    before = R36S.instructions_crc(Polite, :greet)
    Polite.new.greet
    assert_equal before, R36S.instructions_crc(Polite, :greet)
  end

  def test_strings_false_leaves_the_text_of_strings_out
    refute_equal R36S.instructions_crc(First, :check), R36S.instructions_crc(Translated, :check)
    assert_equal R36S.instructions_crc(First, :check, strings: false),
                 R36S.instructions_crc(Translated, :check, strings: false)
    refute_equal R36S.instructions_crc(First, :check, strings: false),
                 R36S.instructions_crc(Changed, :check, strings: false)
  end

  def test_a_block_s_checksum_as_a_method_s
    assert_kind_of Integer, R36S.proc_crc(FIRST_HANDLER)
    assert_equal R36S.proc_crc(FIRST_HANDLER), R36S.proc_crc(MOVED_HANDLER)
    refute_equal R36S.proc_crc(FIRST_HANDLER), R36S.proc_crc(CHANGED_HANDLER)
    assert_nil R36S.proc_crc(:moving?.to_proc)
  end

  def test_nil_without_a_ruby_method_of_its_own
    assert_nil R36S.instructions_crc(First, :missing)
    assert_nil R36S.instructions_crc(Class.new(First), :update)
    assert_nil R36S.instructions_crc(String, :length)
  end
end
