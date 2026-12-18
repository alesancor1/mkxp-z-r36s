require "helper"

# Stand-ins for the game methods the profiler times.
class Scene_Map
  def update
    :scene
  end

  def updateMaps; end

  def updateSpritesets(refresh = false)
    refresh
  end
end

class Interpreter; def update; end; end
class Game_Player; def update; end; end
class TilemapRenderer; def update; end; end
class Sprite_Character; def update; end; end

def update_trainer_bars
  :bars
end

module EventHandlers
  def self.trigger(event, *args)
    [event, args]
  end
end

ENV["R36S_PROFILE"] = "1"
PORT = TestPort.load
LOG = TestPort.capture { R36S.apply_fixes }

class ProfilerTest < Minitest::Test
  def test_started
    assert_match(%r{profiler on: logs/profile\.log}, LOG)
  end

  def test_timed_methods_keep_their_results_and_arguments
    assert_equal :scene, Scene_Map.new.update
    assert_equal true, Scene_Map.new.updateSpritesets(true)
    assert_equal [:on_frame_update, [1, 2]], EventHandlers.trigger(:on_frame_update, 1, 2)
    assert Object.private_method_defined?(:update_trainer_bars)
    assert_equal :bars, update_trainer_bars
  end

  def test_logs_once_per_second
    clock = 1000.0
    R36S::Profiler.define_singleton_method(:now) { clock }
    R36S::Profiler.instance_variable_set(:@window_start, clock)
    26.times do   # 25 x 0.04 s adds up to just under a second
      clock += 0.04
      Scene_Map.new.update
      Graphics.update
    end
    lines = File.readlines(File.join(PORT, "logs", "profile.log"))
    assert_match(/^fps \d+ \| frame 40\.0 \| graphics [\d.]+ \| scene [\d.]+ \[.*\] \| gc /, lines.last)
  end
end
