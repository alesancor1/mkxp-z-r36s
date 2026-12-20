# Pokémon Essentials updates an event, and its sprite, only near the screen
# (within two tiles), unless it is an autorun or parallel event, is being
# moved by a move route, or has "update" in its name. But once an event had
# updated, a flag kept it updating on every later frame, wherever it was: in
# a town, every character, on or off screen, on every frame, which took more
# of the R36S's frame than anything else. Now the flag only lets an event
# finish the step or jump it is making, so one walking off screen doesn't
# stop between tiles; then the screen decides, as Essentials meant.
# Characters off screen stop wandering until the player comes near.
#
# Their sprites already stopped updating then too, but only in Añil's own
# Sprite_Character#update: the plugins wrapped around it (rock climbing,
# footprints, overworld and dynamic shadows) still ran for each, setting
# the values already there. They now skip, when the event isn't updated and
# has no footprints fading or dynamic shadows, once its sprite has updated.
module R36S
  module OffscreenEvents
    # Essentials v21.1's Game_Event#should_update?, as instructions_crc sees it
    STOCK = 0x460af64d

    def should_update?(recalc = false)
      return super if !recalc || !@updated_last_frame || moving? || jumping?
      @updated_last_frame = false
      begin
        super
      ensure
        @updated_last_frame = true
      end
    end
  end

  module OffscreenSprites
    # Sprite_Character#update and the methods it wraps, outermost first, by
    # their fingerprints: the rock climbing base, Marin's footprints,
    # Overworld Shadows EX, the dynamic shadows and Añil's own
    STOCK = [[:update, 0x9ee9304f], [:rockclimb_update, 0x8446d3e9],
             [:footsteps_update, 0x87b96a2a], [:__ow_shadow__update, 0x0ab87ac5],
             [:shadow_update, 0x20b86789]].freeze

    def update
      if @r36s_updated && @character.is_a?(Game_Event) && !@character.should_update? &&
         !@rockclimbbase && @ombrelist.empty? && (!@steps || @steps.empty?)
        return
      end
      super
      @r36s_updated = true
    end
  end
end

if defined?(Game_Event) && Game_Event.method_defined?(:should_update?) &&
   Game_Event.instance_method(:should_update?).owner == Game_Event &&
   R36S.instructions_crc(Game_Event, :should_update?) == R36S::OffscreenEvents::STOCK
  Game_Event.prepend(R36S::OffscreenEvents)
  R36S.log("off-screen events fix applied")
else
  R36S.log("off-screen events fix skipped: Game_Event#should_update? differs from Essentials v21.1")
end

if defined?(Sprite_Character) && R36S::OffscreenSprites::STOCK.all? { |m, crc|
     Sprite_Character.method_defined?(m) && Sprite_Character.instance_method(m).owner == Sprite_Character &&
       R36S.instructions_crc(Sprite_Character, m) == crc
   }
  Sprite_Character.prepend(R36S::OffscreenSprites)
  R36S.log("off-screen sprites fix applied")
else
  R36S.log("off-screen sprites fix skipped: Sprite_Character#update and the plugins around it differ")
end
