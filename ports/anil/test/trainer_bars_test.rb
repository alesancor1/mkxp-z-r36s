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
end
