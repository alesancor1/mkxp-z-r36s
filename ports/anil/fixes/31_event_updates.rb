# Añil updates every event on its map on every frame through five layers of
# scripts: the Lens of Truth's Game_Event#update, the v21.1 Hotfixes' (which
# checks the event against the screen, as the off-screen events' fix has it
# do), Marin's Side Stairs' Game_Character#update, Essentials' and the
# helpers each calls, and then the stairs' trigger check, which looks for the
# event on each of the map's side stairs. Almost always every layer finds
# nothing to do, but on the R36S the calls cost more than the work: in
# Ciudad Verde, with 71 events and 8 side stairs, they took several
# milliseconds of each frame. Now one method does what the layers do, in the
# same order and with the same arithmetic, and calls the game's own methods
# for anything that happens: a step, a move route, a refresh, a trigger. An
# event of the Lens of Truth, or of a class of its own, updates as before.
#
# The sprites of events near the screen with nothing to show (no graphic, or
# transparent, like the exit arrows until the player is next to them) still
# ran every plugin around Añil's Sprite_Character#update on every frame, to
# keep hidden sprites and their hidden shadows where they would be. They now
# update only what Añil's update calls first (the sprite's flash and
# animations), while nothing would show: as soon as the event's graphic,
# transparency, footprints, shadow or animation could, they update fully.
module R36S
  module EventUpdates
    # The methods update does the work of: [class, method, the owner the
    # class finds it in, the fingerprint of the owner's own]. The off-screen
    # events' fix wraps Essentials' should_update?, so that's done too.
    STOCK = [
      ["Game_Event", :update, "Game_Event", 0xf9b7703b],                  # Lens of Truth
      ["Game_Event", :_update_lens, "Game_Event", 0xfacbfc2b],            # v21.1 Hotfixes
      ["Game_Event", :should_update?, "R36S::OffscreenEvents", 0x9c447dc5],
      ["Game_Event", :name, "Game_Event", 0xcadef415],
      ["Game_Event", :check_event_trigger_auto, "Game_Event", 0xeeefd93a], # Side Stairs
      ["Game_Event", :mss_check_events, "Game_Event", 0xa6dca545],
      ["Game_Event", :stair_ceta, "Game_Event", 0xabe18425],              # Essentials
      ["Game_Event", :is_stair_event?, "Game_Event", 0x183e5136],
      ["Game_Character", :update, "Game_Character", 0x7dd97709],          # Side Stairs
      ["Game_Event", :stair_update, "Game_Character", 0xd8fd9e07],        # Essentials
      ["Game_Event", :update_command, "Game_Character", 0x0992d88d],
      ["Game_Event", :update_command_new, "Game_Character", 0x86c9dd3a],
      ["Game_Event", :update_stop, "Game_Character", 0xbb47fb25],
      ["Game_Event", :update_pattern, "Game_Character", 0xc0485cdd],     # Side Stairs
      ["Game_Event", :stair_update_pattern, "Game_Character", 0x600072c0], # Essentials
      ["Game_Event", :pattern_update_speed, "Game_Character", 0x3f5703f0],
      ["Game_Event", :lock?, "Game_Character", 0x463167b9],
      ["Game_Event", :moving?, "Game_Character", 0x9db5df43],             # Side Stairs
      ["Game_Event", :stair_moving?, "Game_Character", 0xa2836bde],       # Essentials
      ["Game_Event", :jumping?, "Game_Character", 0x2b88fd7f],
      ["Game_Event", :on_stair?, "Game_Character", 0x18c1a9e3],
      ["Game_Event", :at_coordinate?, "Game_Character", 0x2f30fde4],
      ["Game_Event", :map, "Game_Character", 0x03b8e713],
      ["Game_Event", :x_offset, "Game_Character", 0xf39eb51e],
      ["Game_Event", :screen_x, "Game_Character", 0xaae5b483],
      ["Game_Event", :screen_y_ground, "Game_Character", 0x275db814]      # Side Stairs
    ].freeze
    # Essentials' should_update?, under the off-screen events' fix
    SHOULD_UPDATE = 0x460af64d
    UPDATE_NAME = /update/i
    EOT = "#EOT".freeze

    # The first method in list that its class doesn't find in the owner
    # given, with the fingerprint given: "Class#method", or nil
    def self.differing(list)
      list.each do |klass, meth, owner, crc|
        k = Object.const_get(klass) rescue nil
        o = Object.const_get(owner) rescue nil
        next if k && o && (k.method_defined?(meth) || k.private_method_defined?(meth)) &&
                k.instance_method(meth).owner == o && R36S.instructions_crc(o, meth) == crc
        return "#{klass}##{meth}"
      end
      nil
    end

    def self.differs
      return "Game_Event" unless defined?(Game_Event)
      differing(STOCK) || begin
        wrapped = Game_Event.instance_method(:should_update?).super_method
        "Game_Event#should_update?" unless wrapped&.owner == Game_Event &&
                                             R36S.instructions_crc(Game_Event, :should_update?) == SHOULD_UPDATE
      end
    end

    # The Lens of Truth's update, then the Hotfixes'
    def update
      return super unless instance_of?(Game_Event)
      name = @event.name
      return super if name.include?(EOT)
      @to_update = r36s_should_update(name)
      @updated_last_frame = false
      return unless @to_update
      @updated_last_frame = true
      @moveto_happened = false
      last_moving = !@move_timer.nil?
      r36s_character_update
      check_event_trigger_after_moving if @move_timer.nil? && last_moving
      if @need_refresh
        @need_refresh = false
        refresh
      end
      r36s_trigger_auto(name)
      return unless @interpreter
      @interpreter.setup(@list, @event.id, @map_id) if !@interpreter.running?
      @interpreter.update
    end

    private

    # should_update?(true): the off-screen events' fix, then Essentials'
    def r36s_should_update(name)
      return true if @updated_last_frame && (!@move_timer.nil? || !@jump_timer.nil?)
      return true if @trigger && (@trigger == 3 || @trigger == 4)
      return true if @move_route_forcing || @moveto_happened
      return true if UPDATE_NAME.match?(name)
      # On a stair, the stairs' screen_y_ground moves the event
      return should_update?(true) if @stair_begin_offset && on_stair?
      map = @map || $game_map
      half_width = @sprite_size[0] / 2
      x = r36s_on_screen(@real_x, map.display_x, Game_Map::X_SUBPIXELS) +
          (@width * Game_Map::TILE_WIDTH / 2) + (@x_offset || 0)
      return false if x - half_width > Graphics.width + (2 * Game_Map::TILE_WIDTH)
      return false if x + half_width < -2 * Game_Map::TILE_WIDTH
      y = r36s_on_screen(@real_y, map.display_y, Game_Map::Y_SUBPIXELS, Game_Map::TILE_HEIGHT)
      return false if y - @sprite_size[1] > Graphics.height + (2 * Game_Map::TILE_HEIGHT)
      return false if y < -2 * Game_Map::TILE_HEIGHT
      true
    end

    # ((real.to_f - display) / subpixels + shift).round, the screen place
    # Essentials works out with floats, each a new object on the R36S's
    # 32-bit Ruby: worked out with integers when both places are integers
    # (an event standing still, a map not scrolling), rounding halves away
    # from zero as Float#round does
    def r36s_on_screen(real, display, subpixels, shift = 0)
      if real.is_a?(Integer) && display.is_a?(Integer)
        twice = 2 * (real - display + (shift * subpixels))
        return twice >= 0 ? (twice + subpixels) / (2 * subpixels) : -((subpixels - twice) / (2 * subpixels))
      end
      place = (real - display) / subpixels
      place += shift unless shift == 0
      place.round
    end

    # Game_Character#update: the stairs' (which only the player's needs), then
    # Essentials', with update_command, update_stop and update_pattern
    def r36s_character_update
      return if $game_temp.in_menu
      time_now = System.uptime
      @last_update_time = time_now if !@last_update_time || @last_update_time > time_now
      @delta_t = time_now - @last_update_time
      @last_update_time = time_now
      return if @delta_t > 0.25
      @moved_last_frame = @moved_this_frame
      @stopped_last_frame = @stopped_this_frame
      @moved_this_frame = false
      @stopped_this_frame = false
      r36s_update_command
      if !@move_timer.nil? || !@jump_timer.nil?
        update_move
      else
        @anime_count += @delta_t if @step_anime
        @stop_count += @delta_t if !@starting && !@locked
      end
      return if @lock_pattern
      if @moved_last_frame && !@moved_this_frame && !@step_anime
        @pattern = @original_pattern
        @anime_count = 0
        return
      end
      if !@moved_last_frame && @moved_this_frame && !@step_anime
        @pattern = (@pattern + 1) % 4 if @walk_anime
        @anime_count = 0
        return
      end
      if @jump_timer.nil?
        speed = @move_time * 2
        speed *= 2 if @move_speed >= 5
      else
        speed = @jump_time * 2
      end
      pattern_time = speed / 4
      return if @anime_count < pattern_time
      @pattern = (@pattern + 1) % 4
      @anime_count -= pattern_time
    end

    def r36s_update_command
      if @wait_count > 0
        return if System.uptime - @wait_start < @wait_count
        @wait_count = 0
        @wait_start = nil
      end
      if @move_route_forcing
        move_type_custom
      elsif !@starting && !@locked && @move_timer.nil? && @jump_timer.nil? && @stop_count >= @command_delay
        case @move_type
        when 1 then move_type_random
        when 2 then move_type_toward_player
        when 3 then move_type_custom
        end
      end
    end

    # check_event_trigger_auto: the stairs', then Essentials'
    def r36s_trigger_auto(name)
      r36s_side_stairs(name)
      return if (@stair_begin_offset && on_stair?) || $game_player.on_stair?
      case @trigger
      when 2
        x = $game_player.x
        y = $game_player.y
        if x >= @x && x < @x + @width && y > @y - @height && y <= @y && @jump_timer.nil? && over_trigger?
          start
        end
      when 3
        start
      end
    end

    # mss_check_events: an event on a side stair's tile takes to the stair.
    # Being on a stair can only change as the loop ends, so it's asked once.
    def r36s_side_stairs(name)
      return if !($game_map && $game_map.events)
      return if name == "Slope"
      stairs = $game_map.side_stairs[$game_map.map_id]
      return if stairs.nil?
      return if @stair_begin_offset && on_stair?
      x = (@real_x / Game_Map::REAL_RES_X).round
      y = (@real_y / Game_Map::REAL_RES_Y).round
      stairs.each do |stair|
        next unless x == stair.x && y == stair.y && stair.is_stair_event?
        next if $game_player.x == stair.x && $game_player.y == stair.y
        slope(*stair.get_stair_data)
        return
      end
    end
  end

  module HiddenSprites
    # Sprite_Character#update and the methods it wraps, outermost first,
    # refresh_graphic (whose check comes first in hidden?), Overworld
    # Shadows EX's Sprite_OWShadow#update, and RPG::Sprite#update
    # (the off-screen events' fix wraps the outermost)
    STOCK = [["Sprite_Character", :update, "R36S::OffscreenSprites", 0x6f8fad77],
             ["Sprite_Character", :rockclimb_update, "Sprite_Character", 0x8446d3e9],
             ["Sprite_Character", :footsteps_update, "Sprite_Character", 0x87b96a2a],
             ["Sprite_Character", :__ow_shadow__update, "Sprite_Character", 0x0ab87ac5],
             ["Sprite_Character", :shadow_update, "Sprite_Character", 0x20b86789],
             ["Sprite_Character", :refresh_graphic, "Sprite_Character", 0xeb169134],
             ["Sprite_OWShadow", :update, "Sprite_OWShadow", 0x04bf7f20],
             ["RPG::Sprite", :update, "RPG::Sprite", 0xc314503c]].freeze

    def update
      if @r36s_updated && @character.is_a?(Game_Event)
        if !@character.should_update?
          # The off-screen events' fix does the same
          return if !@rockclimbbase && @ombrelist.empty? && (!@steps || @steps.empty?)
        elsif r36s_hidden?
          RPG_SPRITE_UPDATE.bind_call(self)
          return
        end
      end
      super
    end

    private

    # Whether the sprite, its shadow and its footprints show nothing, and an
    # update would leave them so
    def r36s_hidden?
      c = @character
      # refresh_graphic would keep the graphic
      return false unless @tile_id == c.tile_id && @character_name == c.character_name &&
                          @character_hue == c.character_hue && @oldbushdepth == c.bush_depth
      # No graphic, or a transparent character's, hidden
      return false if @charbitmap && (!c.transparent || visible)
      return false unless c.animation_id == 0 && @animations.empty? && @loopAnimations.empty?
      return false if @reflection || @surfbase || @rockclimbbase || !@ombrelist.empty?
      # Footprints: none fading, and none to make
      return false if (@steps && !@steps.empty?) || c.x != @old_x || c.y != @old_y
      return false if c.jumping?
      shadow = @ow_shadow
      !shadow || shadow.r36s_stays_hidden?(c)
    end
  end

  # Overworld Shadows EX's Sprite_OWShadow, for HiddenSprites
  module HiddenShadow
    # Whether an update would leave the shadow hidden, or leave it alone
    def r36s_stays_hidden?(event)
      return true if @disposed || !$scene.is_a?(Scene_Map)
      sprite = @sprite
      !sprite.nil? && !sprite.disposed? && !sprite.visible && (!@rsprite.visible || !event.shows_shadow?)
    end
  end
end

differs = R36S::EventUpdates.differs
if differs
  R36S.log("event updates fix skipped: #{differs} differs")
else
  Game_Event.prepend(R36S::EventUpdates)
  R36S.log("event updates fix applied")
end

differs = R36S::EventUpdates.differing(R36S::HiddenSprites::STOCK)
if differs
  R36S.log("hidden sprites fix skipped: #{differs} differs")
else
  R36S::HiddenSprites.const_set(:RPG_SPRITE_UPDATE, RPG::Sprite.instance_method(:update))
  Sprite_OWShadow.include(R36S::HiddenShadow)
  Sprite_Character.prepend(R36S::HiddenSprites)
  R36S.log("hidden sprites fix applied")
end
