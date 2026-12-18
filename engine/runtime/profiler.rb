# Frame profiler, loaded when the launcher finds a "profile" file in the port
# folder. Once per second it appends to logs/profile.log the average time per
# frame spent in the main parts of the map update, plus Ruby GC activity:
#
#   fps 31 | frame 32.1 | graphics 9.8 | scene 21.0 [maps 6.1 player 1.2 spritesets 11.3 ...] | gc 2.0/s 3.1 ms | alloc 9.1k/frame
#
# Times are milliseconds per frame. "graphics" is Graphics.update: drawing
# plus waiting for the display; mkxp-z's own "frame stats" lines in
# logs/mkxp-z.log split that part further.
module R36S
  module Profiler
    @time = Hash.new(0.0)
    @frames = 0

    class << self
      attr_reader :time

      def now
        Process.clock_gettime(Process::CLOCK_MONOTONIC)
      end

      # Time every call of +meth+ in +owner+ (a class or a singleton class)
      # under +label+.
      def wrap(owner, meth, label)
        return false unless owner.method_defined?(meth) || owner.private_method_defined?(meth)
        private_method = owner.private_method_defined?(meth)
        mod = Module.new do
          define_method(meth) do |*args, **kwargs, &block|
            start = Profiler.now
            begin
              super(*args, **kwargs, &block)
            ensure
              Profiler.time[label] += Profiler.now - start
            end
          end
          private meth if private_method
        end
        owner.prepend(mod)
        true
      end

      def start
        Dir.mkdir(LOG_DIR) unless Dir.exist?(LOG_DIR)
        @log = File.open(File.join(LOG_DIR, "profile.log"), "a")
        @log.sync = true
        @log.puts("# #{Time.now} #{RUBY_DESCRIPTION}")
        @window_start = now
        @gc_count = GC.count
        @gc_time = GC.stat[:time]
        @allocated = GC.stat(:total_allocated_objects)
      end

      def frame_done
        @frames += 1
        elapsed = now - @window_start
        return if elapsed < 1.0
        per_frame = ->(label) { format("%.1f", @time[label] * 1000 / @frames) }
        parts = ["fps #{(@frames / elapsed).round}",
                 "frame #{format('%.1f', elapsed * 1000 / @frames)}",
                 "graphics #{per_frame.call(:graphics)}"]
        if @time.key?(:scene)   # on the map
          inner = %i[interpreter player maps spritesets tilemap characters frame_update trainer_bars]
                  .select { |l| @time.key?(l) }.map { |l| "#{l} #{per_frame.call(l)}" }
          parts << "scene #{per_frame.call(:scene)} [#{inner.join(' ')}]"
        end
        gc_count = GC.count
        gc_time = GC.stat[:time]
        allocated = GC.stat(:total_allocated_objects)
        gc = "gc #{format('%.1f', (gc_count - @gc_count) / elapsed)}/s"
        gc += " #{format('%.1f', (gc_time - @gc_time).to_f / @frames)} ms" if gc_time
        parts << gc
        parts << "alloc #{format('%.1f', (allocated - @allocated) / 1000.0 / @frames)}k/frame"
        @log.puts(parts.join(" | "))
        @time.clear
        @frames = 0
        @window_start = now
        @gc_count = gc_count
        @gc_time = gc_time
        @allocated = allocated
      end
    end
  end
end

# Labels nest: [...] are parts of "scene", and tilemap, characters and
# frame_update are parts of spritesets. interpreter covers every event script
# (the map's and parallel processes), so it overlaps maps.
begin
  p = R36S::Profiler
  p.start
  p.wrap(Graphics.singleton_class, :update, :graphics)
  Graphics.singleton_class.prepend(Module.new do
    def update(*args)
      super
    ensure
      R36S::Profiler.frame_done
    end
  end)
  p.wrap(Scene_Map, :update, :scene) if defined?(Scene_Map)
  p.wrap(Scene_Map, :updateMaps, :maps) if defined?(Scene_Map)
  p.wrap(Scene_Map, :updateSpritesets, :spritesets) if defined?(Scene_Map)
  p.wrap(Interpreter, :update, :interpreter) if defined?(Interpreter)
  p.wrap(Game_Player, :update, :player) if defined?(Game_Player)
  p.wrap(TilemapRenderer, :update, :tilemap) if defined?(TilemapRenderer)
  p.wrap(Sprite_Character, :update, :characters) if defined?(Sprite_Character)
  p.wrap(Object, :update_trainer_bars, :trainer_bars)
  if defined?(EventHandlers) && EventHandlers.respond_to?(:trigger)
    EventHandlers.singleton_class.prepend(Module.new do
      def trigger(event, *args)
        return super unless event == :on_frame_update
        start = R36S::Profiler.now
        begin
          super
        ensure
          R36S::Profiler.time[:frame_update] += R36S::Profiler.now - start
        end
      end
    end)
  end
  R36S.log("profiler on: logs/profile.log")
rescue StandardError => e
  R36S.log("profiler not started: #{e.class}: #{e.message}")
end
