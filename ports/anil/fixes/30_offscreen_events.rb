# Pokémon Essentials updates an event, and its sprite, only near the screen
# (within two tiles), unless it is an autorun or parallel event, is being
# moved by a move route, or has "update" in its name. But once an event had
# updated, a flag kept it updating on every later frame, wherever it was: in
# a town, every character, on or off screen, on every frame, which took more
# of the R36S's frame than anything else. Now the flag only lets an event
# finish the step or jump it is making, so one walking off screen doesn't
# stop between tiles; then the screen decides, as Essentials meant.
# Characters off screen stop wandering until the player comes near.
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
end

if defined?(Game_Event) && Game_Event.method_defined?(:should_update?) &&
   Game_Event.instance_method(:should_update?).owner == Game_Event &&
   R36S.instructions_crc(Game_Event, :should_update?) == R36S::OffscreenEvents::STOCK
  Game_Event.prepend(R36S::OffscreenEvents)
  R36S.log("off-screen events fix applied")
else
  R36S.log("off-screen events fix skipped: Game_Event#should_update? differs from Essentials v21.1")
end
