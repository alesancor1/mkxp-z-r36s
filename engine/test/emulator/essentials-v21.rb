# The emulator's bed for Pokémon Essentials v21 games (README.md here), loaded
# after the port's fixes, before a scenario's setup and the probes; never
# shipped. Instead of the title screen it starts a new game on BED_MAP
# (default: where the game starts), puts the player on the map's longest
# straight row or column (BED_AXIS=y) the player can walk, or the one
# through BED_AT=x,y, and plays BED_PHASES: standing, walking and running
# back and forth, on a virtual clock, so that every run sees the same times.
# It writes to BED_OUT:
#   times.txt   ms per frame of the main map methods, per phase
#               (BED_WRAPS=0 times none; tilemap only the map renderer)
#   state.txt   BED_STATE=1: every sprite, each frame; 2: without where the
#               hidden tiles are; 3: only the sprites shown
#   events.txt  BED_EVENTS=1: the instance variables of the player, each
#               event and each follower, each frame
#   allocs.txt  BED_ALLOCS=1: the objects the game made a frame, by phase,
#               without the bed's own; it times no method, since timing
#               makes objects
#   snapN.raw   BED_SNAP=30,60: the screen at those frames, RGBA, its width
#               and height in snapN.size
# BED_SETTILE=40 changes the tile next to the player at frame 40.
module R36SBed
  OUT = ENV.fetch("BED_OUT", "/out")
  FPS = Float(ENV.fetch("BED_FPS", "60"))
  MAP = ENV["BED_MAP"] && Integer(ENV["BED_MAP"])
  PHASES = ENV.fetch("BED_PHASES", "idle:120,walk:240,run:240").split(",").map do |p|
    name, frames = p.split(":")
    [name.to_sym, Integer(frames)]
  end
  SNAPS = ENV.fetch("BED_SNAP", "").split(",").map { |s| Integer(s) }
  STATE = ENV.fetch("BED_STATE", "0")
  AXIS = ENV.fetch("BED_AXIS", "x")
  ALONG_Y = AXIS == "y"
  FORWARD, BACK = ALONG_Y ? [2, 8] : [6, 4]
  AT = ENV["BED_AT"]&.split(",")&.map { |n| Integer(n) }
  SETTILE = ENV["BED_SETTILE"] && Integer(ENV["BED_SETTILE"])
  EVENTS = ENV["BED_EVENTS"] == "1"
  ALLOCS = ENV["BED_ALLOCS"] == "1"
  # 9:15 on 14 February 2025, the time of day when the virtual clock starts
  DAY = Time.local(2025, 2, 14, 9, 15, 0)
  SIMPLE = [Integer, Float, String, Symbol, TrueClass, FalseClass, NilClass].freeze

  @frame = 0
  @times = Hash.new(0.0)
  @calls = Hash.new(0)
  @dir = 6
  @started = false
  @ticks = 0
  @now = 1000.0
  @allocs = {}
  @alloc_mark = nil

  class << self
    attr_reader :frame
    attr_accessor :started

    def now
      Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end

    def add(label, seconds)
      @times[label] += seconds
      @calls[label] += 1
    end

    # Times every call of owner#meth under label, for times.txt.
    def wrap(owner, meth, label)
      unless owner.method_defined?(meth) || owner.private_method_defined?(meth)
        $stdout.puts("[bed] no #{owner}##{meth} to time")
        return
      end
      private_method = owner.private_method_defined?(meth)
      owner.prepend(Module.new do
        define_method(meth) do |*args, **kwargs, &block|
          start = R36SBed.now
          begin
            super(*args, **kwargs, &block)
          ensure
            R36SBed.add(label, R36SBed.now - start)
          end
        end
        private meth if private_method
      end)
    end

    def phase
      f = @frame
      PHASES.each do |name, frames|
        return name if f < frames
        f -= frames
      end
      nil
    end

    def total_frames
      PHASES.sum { |_name, frames| frames }
    end

    def running?
      phase == :run
    end

    # The run of tiles the player can walk along in direction dir (6 right, 2
    # down) through BED_AT: [score, from, to, line]
    def line_at(map, dir)
      x, y = AT
      at, line, along = dir == 6 ? [x, y, map.width] : [y, x, map.height]
      # Whether the player can step from tile i to the next one
      walkable = ->(i) { dir == 6 ? $game_player.passable?(i, line, 6) : $game_player.passable?(line, i, 2) }
      from = at
      from -= 1 while from > 0 && walkable.call(from - 1)
      to = at
      to += 1 while to < along - 1 && walkable.call(to)
      to - from >= 4 ? [0, from, to, line] : nil
    end

    # The longest run of tiles the player can walk along in direction dir (6
    # right, 2 down), nearest the middle of the map: [score, from, to, line].
    def find_line(map, dir)
      return line_at(map, dir) if AT
      across, along = dir == 6 ? [map.height, map.width] : [map.width, map.height]
      middle = across / 2
      best = nil
      across.times do |line|
        i = 0
        while i < along - 1
          from = i
          i += 1 while i < along - 1 && (dir == 6 ? $game_player.passable?(i, line, 6) : $game_player.passable?(line, i, 2))
          length = i - from
          score = (length * 4) - (line - middle).abs
          best = [score, from, i, line] if length >= 4 && (!best || score > best[0])
          i += 1
        end
      end
      best
    end

    def setup_map
      $map_factory = PokemonMapFactory.new(MAP) if MAP
      # The player picks a character in the intro, which the bed skips
      pbChangePlayer(1) if $player.character_ID < 1
      $player.has_running_shoes = true
      line = find_line($game_map, AXIS == "y" ? 2 : 6)
      unless line
        raise "map #{$game_map.map_id} has no #{AXIS == 'y' ? 'column' : 'row'} of 4 tiles to walk" \
              "#{AT ? " through #{AT.join(',')}" : ''}"
      end
      _score, from, to, at = line
      @line = [from, to]
      if AT
        $game_player.moveto(*AT)
      else
        AXIS == "y" ? $game_player.moveto(at, from) : $game_player.moveto(from, at)
      end
      # Camera scripts can leave the camera behind on moveto
      $game_player.center($game_player.x, $game_player.y)
      $game_player.refresh
      $PokemonEncounters.setup($game_map.map_id)
      $game_map.update
      $stdout.puts("[bed] map #{$game_map.map_id} #{$game_map.name} #{$game_map.width}x#{$game_map.height}, " \
                   "#{$game_map.events.size} events, #{AXIS == 'y' ? 'column x' : 'row y'} #{at}, #{from}..#{to}")
    end

    # The direction the bed holds: back and forth along the line, while
    # walking or running. The game asks for it during its frame, so it makes
    # no objects, for allocs.txt.
    def dir4
      name = phase
      return 0 unless name == :walk || name == :run
      at = ALONG_Y ? $game_player.y : $game_player.x
      @dir = FORWARD unless @dir == FORWARD || @dir == BACK
      unless $game_player.moving?
        @dir = BACK if @dir == FORWARD && at >= @line[1]
        @dir = FORWARD if @dir == BACK && at <= @line[0]
      end
      @dir
    end

    def set_tile
      x = $game_player.x + 1
      y = $game_player.y
      old = $game_map.data[x, y, 0]
      $game_map.data[x, y, 0] = old == 384 ? 385 : 384
      $stdout.puts("[bed] frame #{@frame}: tile #{x},#{y} #{old} -> #{$game_map.data[x, y, 0]}")
    end

    def report(name, frames)
      lines = ["== #{name} (#{frames} frames) player #{$game_player.x},#{$game_player.y} " \
               "moving #{$game_player.moving?} interpreter #{pbMapInterpreterRunning?} " \
               "message #{$game_temp.message_window_showing} steps #{$stats&.distance_walked}"]
      @times.sort_by { |_label, t| -t }.each do |label, t|
        lines << format("%-28s %8.2f ms/frame %8.1f calls/frame", label, t * 1000 / frames, @calls[label].to_f / frames)
      end
      File.open(File.join(OUT, "times.txt"), "a") { |f| f.puts(lines) }
      @times.clear
      @calls.clear
    end

    def dump_state
      return unless $scene.is_a?(Scene_Map)
      sprites = []
      ObjectSpace.each_object(Sprite) do |s|
        next if s.disposed? || (STATE == "3" && !s.visible)
        b = s.bitmap
        v = s.viewport
        r = s.src_rect
        if s.is_a?(TilemapRenderer::TileSprite)
          tile = [s.filename, s.tile_id, s.is_autotile, s.animated, s.priority, s.shows_reflection, s.bridge,
                  s.need_refresh]
          pos = [s.x, s.y, s.z] unless STATE == "2" && !s.visible
        else
          tile = nil
          pos = [s.x, s.y, s.z]
        end
        sprites << [s.class.name, pos, s.ox, s.oy, s.visible, s.opacity,
                    [r.x, r.y, r.width, r.height], b ? [b.width, b.height] : nil,
                    [s.tone.red, s.tone.green, s.tone.blue, s.tone.gray],
                    [s.color.red, s.color.green, s.color.blue, s.color.alpha],
                    s.blend_type, s.zoom_x, s.zoom_y, s.angle, s.bush_depth,
                    v ? [v.rect.x, v.rect.y, v.rect.width, v.rect.height, v.z, v.ox, v.oy] : nil, tile].inspect
      end
      File.open(File.join(OUT, "state.txt"), "a") do |f|
        f.puts("frame #{@frame} player #{$game_player.x},#{$game_player.y} " \
               "#{$game_player.real_x},#{$game_player.real_y} display #{$game_map.display_x},#{$game_map.display_y}")
        sprites.sort.each { |line| f.puts(line) }
      end
    end

    # A value of an event's, for events.txt: plain ones as they are, the
    # game's objects by what they are
    def value(v, depth = 0)
      case v
      when *SIMPLE then v.inspect
      when Array then depth > 1 ? "[#{v.size}]" : "[#{v.map { |e| value(e, depth + 1) }.join(',')}]"
      when Hash
        depth > 1 ? "{#{v.size}}" : "{#{v.map { |k, e| "#{value(k, depth + 1)}=>#{value(e, depth + 1)}" }.join(',')}}"
      when RPG::MoveRoute then "MoveRoute(#{v.list.size},#{v.repeat},#{v.skippable})"
      when RPG::Event then "Event#{v.id}"
      when RPG::Event::Page then "Page"
      when RPG::EventCommand then "Cmd#{v.code}"
      when Game_Map then "Map#{v.map_id}"
      when Interpreter
        "Interpreter(#{v.running?},#{v.instance_variable_get(:@index).inspect},#{v.instance_variable_get(:@event_id).inspect})"
      when Game_Character then "#{v.class}#{v.id}"
      else v.class.name
      end
    end

    def character(ch)
      ch.instance_variables.sort.map { |iv| "#{iv}=#{value(ch.instance_variable_get(iv))}" }.join(" ")
    end

    def dump_events
      return unless $game_map && $game_player
      File.open(File.join(OUT, "events.txt"), "a") do |f|
        f.puts("frame #{@frame} map #{$game_map.map_id} display #{$game_map.display_x},#{$game_map.display_y}")
        f.puts("player #{character($game_player)}")
        $game_map.events.keys.sort.each { |id| f.puts("ev#{id} #{character($game_map.events[id])}") }
        $game_temp&.followers&.each_follower { |event, _follower| f.puts("follower #{character(event)}") }
      end
    end

    # The objects the game made since the bed's work on the frame before
    def count_allocs
      now = GC.stat(:total_allocated_objects)
      name = phase
      (@allocs[name] ||= []) << (now - @alloc_mark) if @alloc_mark && name
    end

    def write_allocs
      File.open(File.join(OUT, "allocs.txt"), "w") do |f|
        @allocs.each do |name, counts|
          sorted = counts.sort
          f.puts(format("%-5s %4d frames  objects a frame: mean %7.1f  median %6d  max %7d",
                        name, counts.size, counts.sum.fdiv(counts.size), sorted[counts.size / 2], sorted.last))
        end
      end
    end

    def frame_done
      return unless @started
      set_tile if SETTILE == @frame
      name = phase
      if SNAPS.include?(@frame)
        snap = Graphics.snap_to_bitmap
        File.binwrite(File.join(OUT, "snap#{@frame}.raw"), snap.raw_data)
        File.write(File.join(OUT, "snap#{@frame}.size"), "#{snap.width} #{snap.height}")
        snap.dispose
      end
      dump_state if %w[1 2 3].include?(STATE)
      dump_events if EVENTS
      @frame += 1
      if phase != name
        start = PHASES.take_while { |n, _f| n != name }.sum { |_n, f| f }
        report(name, @frame - start)
        write_allocs if ALLOCS
      end
      if @frame >= total_frames
        $stdout.puts("[bed] done after #{@frame} frames")
        $stdout.flush
        exit!(0)
      end
      @alloc_mark = GC.stat(:total_allocated_objects) if ALLOCS
    end

    # The virtual clock: 1/FPS seconds a frame. The game moves characters by
    # the time gone by, and skips frames longer than 0.25 s, as every one is
    # under qemu.
    def tick
      @ticks += 1
      @now = 1000.0 + (@ticks / FPS)
    end

    def virtual_time
      @now
    end
  end

  class Start
    def main
      srand(1)
      Game.start_new
      R36SBed.setup_map
      R36SBed.started = true
    end
  end
end

def pbCallTitle
  R36SBed::Start.new
end

module System
  class << self
    def unscaled_uptime
      R36SBed.virtual_time
    end

    unless method_defined?(:real_uptime)
      def uptime
        R36SBed.virtual_time
      end
    end
  end
end

# The time of day: R36SBed::DAY plus the virtual time gone by
def pbGetTimeNow
  R36SBed::DAY + (R36SBed.virtual_time - 1000.0)
end

# Essentials shows an error in a message box, then waits half a second of
# System.uptime, which stands still between frames on the virtual clock: the
# run would hang until its timeout. The error goes to the log, and the run
# stops.
def pbPrintException(error)
  $stdout.puts("[bed] #{error.class}: #{error.message}")
  Array(error.backtrace).first(20).each do |line|
    $stdout.puts("  #{line.sub(/Section(\d+)/) { $RGSS_SCRIPTS[$1.to_i][1] }}")
  rescue StandardError
    $stdout.puts("  #{line}")
  end
  $stdout.flush
  exit!(1)
end

module Input
  class << self
    alias r36s_bed_dir4 dir4
    def dir4
      R36SBed.started ? R36SBed.dir4 : r36s_bed_dir4
    end

    alias r36s_bed_press press?
    def press?(button)
      return R36SBed.running? if R36SBed.started && button == Input::ACTION
      r36s_bed_press(button)
    end
  end
end

# Alias-chained, as preload.rb does, so that the probes, loaded after the
# bed, can prepend to it. The game's frame ends here, where allocs.txt
# counts it.
class << Graphics
  alias r36s_bed_update update
  def update
    R36SBed.count_allocs if R36SBed::ALLOCS && R36SBed.started
    start = R36SBed.now
    r36s_bed_update
    R36SBed.tick
    R36SBed.add(:graphics, R36SBed.now - start)
    R36SBed.frame_done
  end
end

unless ENV["BED_WRAPS"] == "0" || R36SBed::ALLOCS
  parts = [[Scene_Map, :update, :scene], [Scene_Map, :updateMaps, :maps],
           [Scene_Map, :updateSpritesets, :spritesets], [Interpreter, :update, :interpreter],
           [Game_Player, :update, :player], [Game_Map, :update, :game_map], [Game_Event, :update, :event_update],
           [TilemapRenderer, :update, :tilemap], [Sprite_Character, :update, :sprite_character],
           [Spriteset_Map, :update, :spriteset_map], [Spriteset_Global, :update, :spriteset_global],
           [AnimationSprite, :update, :animation_sprite], [Object, :pbDayNightTint, :daynight_tint],
           [Game_Character, :calculate_bush_depth, :bush_depth], [Game_System, :update, :game_system],
           [Game_Screen, :update, :game_screen], [Input.singleton_class, :update, :input]]
  parts.select! { |_owner, _meth, label| label == :tilemap } if ENV["BED_WRAPS"] == "tilemap"
  parts.each { |owner, meth, label| R36SBed.wrap(owner, meth, label) }
  if ENV["BED_WRAPS"] != "tilemap" && defined?(EventHandlers) && EventHandlers.respond_to?(:trigger)
    EventHandlers.singleton_class.prepend(Module.new do
      def trigger(event, *args)
        return super unless event == :on_frame_update
        start = R36SBed.now
        begin
          super
        ensure
          R36SBed.add(:on_frame_update, R36SBed.now - start)
        end
      end
    end)
  end
end
R36S.log("bed ready")
