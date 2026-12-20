# Frame profiler, loaded when the launcher finds a "profile" file in the port
# folder. Once per second it appends to logs/profile.log the average time per
# frame spent drawing and in the map scene, plus Ruby GC activity:
#
#   fps 31 | frame 32.1 | graphics 9.8 | scene 21.0 [maps 6.1 events 4.0 player 1.2 ...] | gc 2.0/s 3.1 ms | alloc 9.1k/frame
#
# Times are milliseconds per frame. "graphics" is Graphics.update: drawing
# plus waiting for the display; mkxp-z's own "frame stats" lines in
# logs/mkxp-z.log split that part further. "scene" is Scene_Map#update; the
# parts in [...] are those the fixes add with R36S.profile (preload.rb), in
# the order they add them: a profile's fixes for the game's framework, and
# the port's own.
module R36S
  module Profiler
    TOP = %i[graphics scene].freeze   # the rest are parts of scene

    @time = Hash.new(0.0)
    @labels = []
    @frames = 0

    class << self
      attr_reader :time, :labels

      def now
        Process.clock_gettime(Process::CLOCK_MONOTONIC)
      end

      # Time every call of +meth+ in +owner+ (a class or a singleton class)
      # under +label+. A method that takes no arguments, as most updates,
      # gets a wrapper that takes none either: one that takes any allocates
      # an Array and a Hash on each call, which, on the hundred or so events
      # and sprites timed each frame, slowed the frame it measured.
      def wrap(owner, meth, label)
        return false unless owner.method_defined?(meth) || owner.private_method_defined?(meth)
        label(label)
        private_method = owner.private_method_defined?(meth)
        mod = Module.new
        if owner.instance_method(meth).arity == 0
          mod.module_eval(<<~RUBY, __FILE__, __LINE__ + 1)
            def #{meth}
              start = ::R36S::Profiler.now
              super
            ensure
              ::R36S::Profiler.time[#{label.inspect}] += ::R36S::Profiler.now - start
            end
          RUBY
        else
          mod.send(:define_method, meth) do |*args, **kwargs, &block|
            start = Profiler.now
            begin
              super(*args, **kwargs, &block)
            ensure
              Profiler.time[label] += Profiler.now - start
            end
          end
        end
        mod.send(:private, meth) if private_method
        owner.prepend(mod)
        true
      end

      # Lists +name+ among the parts of scene, for code that adds to time
      # itself; wrap lists its label
      def label(name)
        @labels << name unless TOP.include?(name) || @labels.include?(name)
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
          inner = @labels.select { |l| @time.key?(l) }.map { |l| "#{l} #{per_frame.call(l)}" }
          parts << "scene #{per_frame.call(:scene)}#{" [#{inner.join(' ')}]" unless inner.empty?}"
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
  R36S.profile_blocks.each do |block|
    block.call(p)
  rescue StandardError => e
    R36S.log("profiler: a part from #{File.basename(block.source_location[0])} isn't timed: #{e.class}: #{e.message}")
  end
  R36S.log("profiler on: logs/profile.log")
rescue StandardError => e
  R36S.log("profiler not started: #{e.class}: #{e.message}")
end
