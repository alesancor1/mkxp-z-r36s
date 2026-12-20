# Añil shows the rustle of the grass twice on each step a character takes in
# tall grass: its grass rustling handler (on_step_taken) adds the rustle,
# then adds it again where it means to add a second, purple one on map 174
# only. Elsewhere the two are the same animation on the same tile from the
# same frame, the second drawn over the first, and the rustle's graphic has
# no see-through pixels: the second changes nothing on screen. Each is a
# sprite updated on every frame until it ends, though, and running through
# grass with a follower kept two dozen of them going. Now, while the handler
# runs, an animation the same as the one it has just added, on the same tile,
# isn't added again; map 174's purple rustle still is.
module R36S
  module GrassRustle
    # Añil 4.1.1's handler and Essentials v21.1's
    # Spriteset_Map#addUserAnimation, as proc_crc and instructions_crc see
    # them
    HANDLER = 0x4036d6ef
    ADD = 0xe0719010

    class << self
      # While the handler runs: true, and what it added last, as
      # [spriteset, arguments, animation]
      attr_accessor :running, :last
    end

    # The handler, run with the rustles it adds checked
    def self.wrap(handler)
      proc do |*args|
        GrassRustle.running = true
        handler.call(*args)
      ensure
        GrassRustle.running = false
        GrassRustle.last = nil
      end
    end

    # Spriteset_Map#addUserAnimation, which while the handler runs gives the
    # animation just added for the same one again
    module Once
      def addUserAnimation(*args)
        return super unless GrassRustle.running
        last = GrassRustle.last
        return last[2] if last && last[0].equal?(self) && last[1] == args
        animation = super
        GrassRustle.last = [self, args, animation]
        animation
      end
    end

    # The game's on_step_taken handlers, by name
    def self.handlers
      events = EventHandlers.class_variable_get(:@@events)[:on_step_taken]
      events&.instance_variable_get(:@callbacks)
    rescue NameError
      nil
    end
  end
end

handlers = defined?(EventHandlers) && R36S::GrassRustle.handlers
handler = handlers.is_a?(Hash) && handlers[:grass_rustling]
if handler.is_a?(Proc) && R36S.proc_crc(handler) == R36S::GrassRustle::HANDLER &&
   defined?(Spriteset_Map) && R36S.instructions_crc(Spriteset_Map, :addUserAnimation) == R36S::GrassRustle::ADD
  handlers[:grass_rustling] = R36S::GrassRustle.wrap(handler)
  Spriteset_Map.prepend(R36S::GrassRustle::Once)
  R36S.log("grass rustle fix applied")
else
  R36S.log("grass rustle fix skipped: the grass rustling handler differs from Añil 4.1.1's")
end
