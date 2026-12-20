require "helper"

# mkxp-z's System.power_state, counting how often the system is asked.
module System
  @asked = 0
  class << self
    attr_accessor :asked

    def power_state
      @asked += 1
      { discharging: true, seconds: nil, percent: 80 - @asked }
    end
  end
end

TestPort.load

class PowerStateTest < Minitest::Test
  def setup
    System.instance_variable_set(:@r36s_power_state, nil)
    System.asked = 0
  end

  def test_asks_the_system_once_every_5_seconds
    first = System.power_state
    10.times { assert_same first, System.power_state }
    assert_equal 1, System.asked
    System.instance_variable_set(:@r36s_power_state_at, System.instance_variable_get(:@r36s_power_state_at) - 5)
    refute_equal first, System.power_state
    assert_equal 2, System.asked
  end

  def test_a_game_that_aliases_it_still_gets_the_state
    System.singleton_class.class_eval do
      alias_method :game_power_state, :power_state
      define_method(:power_state) { game_power_state.merge(game: true) }
    end
    assert System.power_state[:game]
    assert_equal 79, System.power_state[:percent]
  ensure
    System.singleton_class.class_eval { alias_method :power_state, :game_power_state }
  end
end
