require "helper"

# Stand-ins: the engine's System.uptime and a turbo that scales it as Añil's
# does, with the product the other way round, so its fingerprint differs and
# the fix must stand down; it is then tried on the stand-in.
module System
  @now = 1234.5

  class << self
    attr_accessor :now

    def uptime
      @now
    end

    alias_method :unscaled_uptime, :uptime
  end

  def self.uptime
    (unscaled_uptime * SPEEDUP_STAGES[$GameSpeed]) + $SpeedDiference
  end
end
SPEEDUP_STAGES = [1, 2, 2.5].freeze
$GameSpeed = 0
$SpeedDiference = 0

TestPort.load(["ports/anil/fixes/32_uptime.rb"])
LOG = TestPort.capture { R36S.apply_fixes }

class UptimeFixTest < Minitest::Test
  TIMES = [0.0, 0.016, 1234.5, 98_765.4321].freeze
  OFFSETS = [0, 0.0, 3086.25, -12.5].freeze

  def turbo_uptimes
    TIMES.flat_map do |now|
      System.now = now
      (0...SPEEDUP_STAGES.size).flat_map do |speed|
        OFFSETS.map do |offset|
          $GameSpeed = speed
          $SpeedDiference = offset
          [now, speed, offset, System.uptime]
        end
      end
    end
  ensure
    $GameSpeed = 0
    $SpeedDiference = 0
  end

  def test_skipped_unless_the_turbo_is_the_game_s
    assert_match(/uptime fix skipped: the turbo's System.uptime differs/, LOG)
  end

  def test_the_same_times_at_every_speed_and_offset
    before = turbo_uptimes
    System.singleton_class.prepend(R36S::Uptime)
    assert_equal before, turbo_uptimes
    System.now = 77.25
    assert_same System.now, System.uptime
  end
end
