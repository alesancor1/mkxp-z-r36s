require "helper"

# A stand-in for Añil's TrainerSensor that counts repaints.
module TrainerSensor
  class << self
    attr_accessor :created, :paints

    def create(_distance)
      @paints += 1
      @created = true
    end
  end
end

# And for the profiler, the bars' update
def update_trainer_bars
  :bars
end

ENV["R36S_PROFILE"] = "1"
TestPort.load(["ports/anil/fixes/50_trainer_bars.rb"])
LOG = TestPort.capture { R36S.apply_fixes }

class TrainerBarsFixTest < Minitest::Test
  def setup
    TrainerSensor.created = false
    TrainerSensor.paints = 0
  end

  def test_applied
    assert_match(/trainer bars fix applied/, LOG)
  end

  def test_repaints_only_when_the_darkness_changes
    TrainerSensor.create(3)   # bars appear: painted
    TrainerSensor.create(3)
    TrainerSensor.create(2)   # closer: repainted
    TrainerSensor.created = false
    TrainerSensor.create(2)   # bars were hidden: new bitmaps, painted
    assert_equal 3, TrainerSensor.paints
  end

  def test_profiler_times_the_bars
    assert_includes R36S::Profiler.labels, :trainer_bars
    assert_equal :bars, update_trainer_bars
  end
end
