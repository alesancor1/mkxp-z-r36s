# Añil's turbo (its "Turbo" script) makes System.uptime, which everything
# timed on the map reads a few dozen times a frame (movement, animations),
# the engine's time multiplied by the turbo's speed and moved by an offset:
# two more floating-point numbers each time, each a new object for the
# garbage collector on the R36S's 32-bit Ruby. At normal speed, before the
# turbo has ever been used, that is the engine's time times 1, moved by 0:
# the same number. Then it is the engine's time it gives; once the turbo is
# used, the turbo's sum, as before.
module R36S
  module Uptime
    # Añil 4.1.1's System.uptime, as instructions_crc sees it
    STOCK = 0xbbffffa5

    def uptime
      return unscaled_uptime if SPEEDUP_STAGES[$GameSpeed] == 1 && $SpeedDiference == 0
      super
    end
  end
end

if defined?(SPEEDUP_STAGES) && System.respond_to?(:unscaled_uptime) &&
   R36S.instructions_crc(System.singleton_class, :uptime) == R36S::Uptime::STOCK
  System.singleton_class.prepend(R36S::Uptime)
  R36S.log("uptime fix applied")
else
  R36S.log("uptime fix skipped: the turbo's System.uptime differs from Añil 4.1.1's")
end
