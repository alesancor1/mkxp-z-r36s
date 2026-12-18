require "helper"

# A game that loads like Pokémon Essentials: it aliases Graphics.update while
# its scripts load, defines PluginManager.runPlugins and calls it last.
TestPort.load("10_first.rb" => "$applied << :first",
              "20_broken.rb" => "raise 'broken fix'",
              "30_last.rb" => "$applied << :last")
$applied = []
$game_frames = 0

class << Graphics
  alias_method :game_update, :update

  def update
    game_update
    $game_frames += 1
  end
end

module PluginManager
  def self.runPlugins
    $applied << :plugins
    :plugins_result
  end
end

LOG = TestPort.capture do
  Graphics.update
  APPLIED_BEFORE_PLUGINS = $applied.dup
  RESULT = PluginManager.runPlugins
  PluginManager.runPlugins
  3.times { Graphics.update }
end

class PreloadTest < Minitest::Test
  def test_fixes_wait_for_the_plugins
    assert_empty APPLIED_BEFORE_PLUGINS
  end

  def test_fixes_load_once_in_name_order_after_the_plugins
    assert_equal %i[plugins first last plugins], $applied
  end

  def test_run_plugins_returns_the_games_result
    assert_equal :plugins_result, RESULT
  end

  def test_a_broken_fix_is_logged_and_skipped
    assert_match(/20_broken\.rb not applied: RuntimeError: broken fix/, LOG)
  end

  def test_the_games_graphics_update_aliases_still_work
    assert_equal 4, $game_frames
    assert_equal 4, Graphics.frame_count
  end
end
