require "helper"

# Stand-ins: Essentials v21.1's move speeds and walking animation, and a
# player that sets Añil's speeds for each way of moving, as its Advanced
# Items plugin does, without the charsets: its fingerprint differs, so the
# fix must stand down; it is then tried on the stand-in.
class Game_Character
  attr_reader :move_speed, :move_time

  def move_speed=(val)
    @move_speed = val
    # Time taken to traverse one tile (in seconds) for each speed:
    #   1 => 1.0
    #   2 => 0.5
    #   3 => 0.25    # Walking speed
    #   4 => 0.125   # Running speed (2x walking speed)
    #   5 => 0.1     # Cycling speed (1.25x running speed)
    #   6 => 0.05
    case val
    when 6 then @move_time = 0.05
    when 5 then @move_time = 0.1
    else        @move_time = 2.0 / (2**val)
    end
  end

  def pattern_update_speed
    ret = @move_time * 2
    ret *= 2 if @move_speed >= 5   # Cycling speed or faster; slower animation
    ret
  end
end

class Game_Player < Game_Character
  attr_accessor :bumping, :move_route_forcing

  SPEEDS = { walking: 3.5, running: 5.5, cycling: 6, cycling_jumping: 4, surfing: 4.2, surfing_jumping: 3,
             diving: 3, ice_sliding: 5, ascending_waterfall: 2, lifting_fast: 4 }.freeze

  def set_movement_type(type)
    self.move_speed = SPEEDS.fetch(type, 3.5) unless @move_route_forcing
    self.move_speed = 3.5 if @bumping
    nil
  end
end

TestPort.load(["ports/anil/fixes/60_run_speed.rb"])
LOG = TestPort.capture { R36S.apply_fixes }

class RunSpeedFixTest < Minitest::Test
  # [type, bumping, move route forcing]
  CASES = (Game_Player::SPEEDS.keys + [:fishing]).flat_map do |type|
    [[type, false, false], [type, true, false], [type, false, true]]
  end.freeze

  # How the player moves after each case, from speed 4 for the move routes
  def self.moves
    CASES.map do |type, bumping, forcing|
      player = Game_Player.new
      player.move_speed = 4
      player.bumping = bumping
      player.move_route_forcing = forcing
      player.set_movement_type(type)
      [type, bumping, forcing, player.move_speed, player.move_time]
    end
  end

  GAME = moves.freeze

  def setup
    Game_Character.prepend(R36S::RunSpeed::Character) unless Game_Character.ancestors.include?(R36S::RunSpeed::Character)
    Game_Player.prepend(R36S::RunSpeed::Player) unless Game_Player.ancestors.include?(R36S::RunSpeed::Player)
  end

  def running
    Game_Player.new.tap { |player| player.set_movement_type(:running) }
  end

  # Frames a step takes at 60 frames a second: it ends on the first frame at
  # or past its time
  def frames(move_time)
    (move_time * 60).ceil
  end

  def test_skipped_unless_the_movement_is_the_game_s
    assert_match(/run speed fix skipped: the player's movement differs from Añil 4\.1\.1's/, LOG)
  end

  def test_running_takes_5_frames_a_tile_instead_of_3
    game = GAME.find { |type, bumping, forcing, *| type == :running && !bumping && !forcing }
    assert_equal 3, frames(game[4])
    player = running
    assert_equal R36S::RunSpeed::SPEED, player.move_speed
    assert_equal 5, frames(player.move_time)
    # Far enough from 4 and 5 frames that a frame a little shorter or longer
    # than the 60th of a second doesn't change it
    assert_operator player.move_time * 60, :>, 4.3
    assert_operator player.move_time * 60, :<, 4.7
  end

  def test_only_the_fix_s_speed_gets_its_time
    character = Game_Character.new
    [1, 2, 3, 3.5, 4, 4.2, 5, 5.5, 6].each do |speed|
      character.move_speed = speed
      assert_equal (speed == 5 ? 0.1 : speed == 6 ? 0.05 : 2.0 / (2**speed)), character.move_time, speed
    end
  end

  def test_the_walking_animation_shows_a_frame_a_tile_as_before
    player = running
    assert_in_delta player.move_time, player.pattern_update_speed / 4, 1e-12
    game = Game_Player.new
    game.move_speed = R36S::RunSpeed::GAME
    assert_in_delta game.move_time, game.pattern_update_speed / 4, 1e-12
  end

  def test_every_other_way_of_moving_as_before
    changed = self.class.moves.zip(GAME).reject { |now, game| now == game }
    assert_equal [[:running, false, false]], changed.map { |now, _game| now.first(3) }
  end

  def test_a_follower_taking_the_player_s_speed_runs_as_fast
    follower = Game_Character.new
    follower.move_speed = running.move_speed   # as Game_FollowerFactory#update does
    assert_equal running.move_time, follower.move_time
  end
end
