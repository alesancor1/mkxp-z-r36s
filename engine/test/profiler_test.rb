require "helper"

# Stand-ins for the game methods the profiler times: RGSS's Scene_Map, and
# what the Essentials profile and a port's fix add.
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

module EventHandlers
  def self.trigger(event, *args)
    [event, args]
  end
end

def update_gauges
  :gauges
end

ENV["R36S_PROFILE"] = "1"
PORT = TestPort.load({ "engine/profiles/essentials-v21/00_profiler.rb" => nil,
                       "50_gauges.rb" => "R36S.profile { |p| p.wrap(Object, :update_gauges, :gauges) }\n",
                       "60_broken.rb" => "R36S.profile { |_p| raise 'no gauges' }\n" })
LOG = TestPort.capture { R36S.apply_fixes }

class ProfilerTest < Minitest::Test
  def test_started
    assert_match(%r{profiler on: logs/profile\.log}, LOG)
  end

  def test_logs_a_part_that_fails
    assert_match(/profiler: a part from 60_broken\.rb isn't timed: RuntimeError: no gauges/, LOG)
  end

  def test_timed_methods_keep_their_results_and_arguments
    assert_equal :scene, Scene_Map.new.update
    assert_equal true, Scene_Map.new.updateSpritesets(true)
    assert_equal [:on_frame_update, [1, 2]], EventHandlers.trigger(:on_frame_update, 1, 2)
    assert Object.private_method_defined?(:update_gauges)
    assert_equal :gauges, update_gauges
  end

  def test_methods_without_arguments_are_timed_by_wrappers_without_them
    R36S::Profiler.time.delete(:tilemap)
    TilemapRenderer.new.update
    assert R36S::Profiler.time.key?(:tilemap)
    wrapper = TilemapRenderer.instance_method(:update)
    refute_equal TilemapRenderer, wrapper.owner
    assert_equal 0, wrapper.arity
    assert_equal(-1, Scene_Map.instance_method(:updateSpritesets).arity)
  end

  # The profile's parts, then the port's; those the game lacks left out
  def test_parts_in_the_order_the_fixes_add_them
    assert_equal %i[interpreter maps player steps spritesets tilemap characters frame_update gauges],
                 R36S::Profiler.labels
  end

  def test_logs_once_per_second
    clock = 1000.0
    R36S::Profiler.define_singleton_method(:now) { clock }
    R36S::Profiler.instance_variable_set(:@window_start, clock)
    R36S::Profiler.time.clear   # what other tests timed
    26.times do   # 25 x 0.04 s adds up to just under a second
      clock += 0.04
      Scene_Map.new.update
      update_gauges
      Graphics.update
    end
    lines = File.readlines(File.join(PORT, "logs", "profile.log"))
    assert_match(/^fps \d+ \| frame 40\.0 \| graphics [\d.]+ \| scene [\d.]+ \[gauges [\d.]+\] \| gc /, lines.last)
  end
end
