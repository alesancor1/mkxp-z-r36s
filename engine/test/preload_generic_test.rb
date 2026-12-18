require "helper"

# A game without Essentials' plugin loader: fixes load on the first frame.
TestPort.load("10_fix.rb" => "$applied << Graphics.frame_count")
$applied = []

class << Graphics
  alias_method :game_update, :update

  def update
    game_update
  end
end

3.times { Graphics.update }

class PreloadGenericTest < Minitest::Test
  def test_fixes_load_once_before_the_first_frame
    assert_equal [0], $applied
    assert_equal 3, Graphics.frame_count
  end
end
