require "helper"

# A stand-in for Essentials' Kernel#validate, which this one isn't (its
# fingerprint differs): the fix must stand down. FastValidate is then tried
# over a validate that counts its calls.
module Kernel
  private

  def validate(value_pairs)
    raise ArgumentError, "stand-in: #{value_pairs.inspect}"
  end
end

TestPort.load(["engine/profiles/essentials-v21/20_validate.rb"])
LOG = TestPort.capture { R36S.apply_fixes }

class Checked
  attr_reader :full_checks

  def initialize
    @full_checks = 0
  end

  def check(pairs)
    validate(pairs)
  end

  private

  def validate(_value_pairs)
    @full_checks += 1
    raise ArgumentError, "invalid"
  end
end
Checked.prepend(R36S::FastValidate)

class ValidateFixTest < Minitest::Test
  def setup
    @checked = Checked.new
  end

  def test_stands_down_unless_validate_is_essentials
    assert_match(/validate fix skipped: Kernel#validate differs/, LOG)
  end

  def test_right_arguments_pass_without_the_full_check
    assert_nil @checked.check(:a => [Symbol, String], 1 => Integer, "x" => :upcase)
    assert_equal 0, @checked.full_checks
  end

  def test_a_wrong_argument_gets_the_full_check
    [{ 1 => [Symbol, String] }, { :a => Integer }, { 1 => :upcase }, :not_a_hash].each do |pairs|
      assert_raises(ArgumentError) { @checked.check(pairs) }
    end
    assert_equal 4, @checked.full_checks
  end
end
