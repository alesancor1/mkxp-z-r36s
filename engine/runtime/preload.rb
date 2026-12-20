# Loaded by mkxp-z before the game's own scripts (mkxp.json "preloadScript").
#
# Patches in r36s/patches/ change the game's script text right away, in memory
# (patcher.rb). Fixes in r36s/fixes/ change the game's methods, so they load
# once the game has defined them: right after Pokémon Essentials loads its
# plugins (PluginManager.runPlugins), or on the first frame in other games.
# The game's files are never modified.
module R36S
  DIR = File.dirname(File.expand_path(__FILE__))
  LOG_DIR = File.join(File.dirname(DIR), "logs")

  def self.log(message)
    $stdout.puts("[r36s] #{message}")
    $stdout.flush
  end

  def self.applied?
    @applied
  end

  # A checksum of the instructions owner's own meth compiles to (beneath any
  # module prepended to owner), without file names or line numbers: the same
  # source gives the same checksum in any game, before and after the method
  # first runs. A fix that replaces some of a method's work checks with it
  # that the game left the method as the fix expects. nil if owner doesn't
  # define meth itself. strings: false leaves the text of string literals
  # out, for a method games translate.
  def self.instructions_crc(owner, meth, strings: true)
    return nil unless owner.method_defined?(meth) || owner.private_method_defined?(meth)
    m = owner.instance_method(meth)
    m = m.super_method while m && m.owner != owner
    iseq = m && RubyVM::InstructionSequence.of(m)
    iseq && iseq_crc(iseq, strings)
  end

  # The same checksum for a block or proc, such as an event handler
  def self.proc_crc(block, strings: true)
    iseq = RubyVM::InstructionSequence.of(block)
    iseq && iseq_crc(iseq, strings)
  end

  def self.iseq_crc(iseq, strings)
    require "zlib" unless defined?(Zlib)   # mkxp-z loads it before any script
    text = iseq.disasm.lines.map do |line|
      line = line.sub(/^((?:\| )*== disasm: #<ISeq:[^@]*)@.*$/, '\1>').sub(/\s*\(\s*\d+\)(\[[A-Za-z]+\])?\s*$/, "").rstrip
      # Ruby names the method a super call goes to once the call has run
      line = line.sub(/(invokesuper\s+<calldata!)mid:[^,]*, /, '\1')
      strings ? line : line.gsub(/"(?:[^"\\]|\\.)*"/, '""')
    end
    Zlib.crc32(text.join("\n"))
  end
  private_class_method :iseq_crc

  # The profiler (a "profile" file in the port folder) times the frame and
  # the map scene; fixes add their game's parts of the scene with
  # R36S.profile { |profiler| profiler.wrap(Klass, :meth, :label) }. The
  # blocks run in order when the profiler starts, after every fix has
  # loaded, so the times include the fixes' work.
  def self.profile(&block)
    profile_blocks << block
  end

  def self.profile_blocks
    @profile_blocks ||= []
  end

  def self.apply_fixes
    return if @applied
    @applied = true
    Dir[File.join(DIR, "fixes", "*.rb")].sort.each do |file|
      begin
        load(file)
      rescue StandardError, ScriptError => e
        log("#{File.basename(file)} not applied: #{e.class}: #{e.message}")
      end
    end
    load(File.join(DIR, "profiler.rb")) if ENV["R36S_PROFILE"]
  end

  def self.apply_patches
    files = Dir[File.join(DIR, "patches", "*.patch")]
    return if files.empty?
    load(File.join(DIR, "patcher.rb"))
    Patcher.apply_to_game(files)
  rescue StandardError, ScriptError => e
    log("patches not applied: #{e.class}: #{e.message}")
  end

  # True once the game has defined PluginManager.runPlugins (Essentials).
  def self.plugin_loader?
    !PluginManager.singleton_class.instance_method(:runPlugins).super_method.nil?
  end

  module AfterPlugins
    def runPlugins(*args, &block)
      result = super
      R36S.apply_fixes
      result
    end
  end
end

module PluginManager; end
PluginManager.singleton_class.prepend(R36S::AfterPlugins)
R36S.apply_patches

# Alias chaining, not prepend: games alias Graphics.update while loading, and
# aliasing a method that a prepended module overrides recurses forever.
class << Graphics
  alias_method :r36s_update_before_fixes, :update

  def update(*args)
    R36S.apply_fixes unless R36S.applied? || R36S.plugin_loader?
    r36s_update_before_fixes(*args)
  end
end

# The battery's state, read again at most every 5 seconds. Games ask on every
# frame (Pokémon Essentials, to warn when it is low), and each answer reads
# files in /sys/class/power_supply.
if defined?(System) && System.respond_to?(:power_state)
  class << System
    alias_method :r36s_power_state, :power_state

    def power_state(*args)
      now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      return @r36s_power_state if @r36s_power_state && args.empty? && now - @r36s_power_state_at < 5
      state = r36s_power_state(*args)
      @r36s_power_state, @r36s_power_state_at = state, now if args.empty?
      state
    end
  end
end
