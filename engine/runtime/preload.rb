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
