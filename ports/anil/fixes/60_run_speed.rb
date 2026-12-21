# Añil runs at move speed 5.5, a tile in 0.044 seconds, where Pokémon
# Essentials runs at 4, a tile in 0.125, and Añil's bicycle takes 0.05. A
# step ends on the first frame at or past its time, so on the R36S, at 60
# frames a second, that is a tile every 3 frames, 20 tiles a second as on
# the bicycle, the screen moving 12 pixels a frame (8 on a step's last).
# Every step runs the game's step handlers (encounters, tall grass,
# footprints, exit arrows) and brings new tiles on screen, so running put
# the most work in each second, and a frame the console dropped jumped 24
# pixels.
#
# Running now takes 0.075 seconds a tile: a tile every 5 frames, 12 tiles a
# second, 40% slower than the game, the screen moving 6.4 pixels a frame.
# 4.5 frames is as far as it can be from 4 and 5, so a frame a little
# shorter or longer than a 60th of a second doesn't change it. Its speed is
# 5.01, which Essentials would make a tile every 0.062 seconds, 4 frames:
# where a character is given 5.01, it gets the 0.075 instead. A speed of 5
# or more keeps the walking animation at one of its four frames for each
# tile, as at 5.5 (Essentials' own 5 is its bicycle's 0.1 seconds, 6
# frames). The following Pokémon takes the player's speed, as it does from
# the game, and so its time. Walking, surfing, cycling and move routes are
# as the game has them.
module R36S
  module RunSpeed
    GAME = 5.5    # Añil 4.1.1's running speed
    SPEED = 5.01
    TIME = 0.075

    # Game_Player#set_movement_type as Añil 4.1.1 has it, in its Advanced
    # Items plugin (the one the game runs) and in its Essentials scripts, and
    # Essentials v21.1's Game_Character#move_speed=, as instructions_crc
    # sees them
    MOVEMENT_TYPE = [0x408487d5, 0xd7aa650c].freeze
    MOVE_SPEED = 0x75b6408a

    # Game_Player#set_movement_type, which sets the player's speed at the
    # start of each step: where the game sets its running speed, this one
    module Player
      def set_movement_type(type)
        ret = super
        self.move_speed = SPEED if type == :running && @move_speed == GAME
        ret
      end
    end

    # Game_Character#move_speed=, for the player and the characters that
    # take its speed
    module Character
      def move_speed=(val)
        super
        @move_time = TIME if val == SPEED
      end
    end
  end
end

if defined?(Game_Player) && defined?(Game_Character) &&
   R36S::RunSpeed::MOVEMENT_TYPE.include?(R36S.instructions_crc(Game_Player, :set_movement_type)) &&
   R36S.instructions_crc(Game_Character, :move_speed=) == R36S::RunSpeed::MOVE_SPEED
  Game_Character.prepend(R36S::RunSpeed::Character)
  Game_Player.prepend(R36S::RunSpeed::Player)
  R36S.log("run speed fix applied")
else
  R36S.log("run speed fix skipped: the player's movement differs from Añil 4.1.1's")
end
