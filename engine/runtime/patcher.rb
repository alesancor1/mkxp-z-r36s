# Applies .patch files (git diff output) to a game's scripts in memory, before
# they run: the game's files stay untouched, and releases carry no game files.
# A path in a patch names a script as `make <port> DEV=1` decompiles it:
#
#   Scripts/<position>_<name>.rb   a script in Data/Scripts.rxdata (position: 4 digits)
#   Plugins/<plugin>/<file>        a Pokémon Essentials plugin file
#
# A patch applies whole or not at all. Hunks must match exactly, but may have
# moved, as with patch(1). Patches change existing scripts only.
require "zlib" unless defined?(Zlib)   # mkxp-z loads it before any script

module R36S
  module Patcher
    class Error < StandardError; end

    Hunk = Struct.new(:line, :old, :new)   # line: 0-based, where old starts
    Change = Struct.new(:path, :hunks)

    PLUGIN_FILE = "Data/PluginScripts.rxdata"

    module_function

    # Names as UTF-8 whatever the game saved them as (RPG Maker XP: binary),
    # without characters that file systems refuse. Works on bytes: a regexp
    # raises on invalid UTF-8.
    def clean(name)
      utf8(name.to_s.b.gsub(%r{[/\\:*?"<>|\x00-\x1f]}n, "_"))
    end

    def script_path(index, name)
      format("Scripts/%04d_%s.rb", index, clean(name.to_s))
    end

    def plugin_path(plugin, file)
      parts = file.to_s.b.split(%r{[/\\]}n).map { |part| clean(part) }
      "Plugins/#{clean(plugin)}/#{parts.join('/')}"
    end

    def utf8(text)
      text.dup.force_encoding(Encoding::UTF_8)
    end

    # { path => text } of a script list as Marshal.load gives it: texts from
    # [3] once mkxp-z has decoded them, else inflated from [2].
    def script_texts(scripts)
      texts = {}
      scripts.each_with_index do |entry, i|
        next unless entry.is_a?(Array)
        text = entry[3].is_a?(String) ? entry[3] : Zlib::Inflate.inflate(entry[2])
        texts[script_path(i, entry[1])] = utf8(text)
      end
      texts
    end

    # { path => [plugin index, file index] } of Data/PluginScripts.rxdata.
    def plugin_files(plugins)
      files = {}
      plugins.each_with_index do |(name, _meta, scripts), i|
        scripts.each_with_index { |(file, _code), j| files[plugin_path(name, file)] = [i, j] }
      end
      files
    end

    def plugin_text(plugins, index)
      i, j = index
      utf8(Zlib::Inflate.inflate(plugins[i][2][j][1]))
    end

    # [Change] in the text of a .patch file.
    def parse(text)
      lines = utf8(text).lines
      changes = []
      i = 0
      while i < lines.size
        line = lines[i]
        if line.start_with?("GIT binary patch")
          raise Error, "binary patches are not supported"
        elsif line.start_with?("--- ") && lines[i + 1]&.start_with?("+++ ")
          from = header_path(line)
          to = header_path(lines[i + 1])
          raise Error, "#{to}: only existing scripts can be changed" if from != to
          changes << Change.new(to, [])
          i += 2
        elsif line.start_with?("@@ ")
          raise Error, "hunk before any file" if changes.empty?
          hunk, i = parse_hunk(lines, i)
          changes.last.hunks << hunk
        else
          i += 1
        end
      end
      raise Error, "no changes in patch" if changes.empty?
      changes
    end

    def header_path(line)
      path = line[4..].chomp("\n")
      path = path.start_with?('"') ? unquote(path) : path.split("\t").first
      raise Error, "only existing scripts can be changed" if path == "/dev/null"
      path.start_with?("a/", "b/") ? path[2..] : path
    end

    # Git quotes paths with special characters C-style: "a/A\303\261il.rb".
    def unquote(path)
      escapes = { "a" => "\a", "b" => "\b", "t" => "\t", "n" => "\n", "v" => "\v", "f" => "\f", "r" => "\r" }
      bytes = path[1...path.rindex('"')].b.gsub(/\\([0-7]{1,3}|.)/n) do
        code = Regexp.last_match(1)
        code.match?(/\A[0-7]/) ? code.to_i(8).chr : escapes.fetch(code, code)
      end
      bytes.force_encoding(Encoding::UTF_8)
    end

    def parse_hunk(lines, i)
      match = lines[i].b.match(/\A@@ -(\d+)(?:,(\d+))? \+\d+(?:,(\d+))? @@/n)
      raise Error, "malformed hunk header: #{lines[i].chomp}" unless match
      old_start = match[1].to_i
      old_count = (match[2] || "1").to_i
      new_count = (match[3] || "1").to_i
      hunk = Hunk.new(old_count.zero? ? old_start : old_start - 1, [], [])
      last = nil
      i += 1
      while i < lines.size
        line = lines[i]
        if line.start_with?("\\")   # "\ No newline at end of file", for the line before
          hunk.old[-1] = hunk.old[-1].chomp("\n") if last == " " || last == "-"
          hunk.new[-1] = hunk.new[-1].chomp("\n") if last == " " || last == "+"
        elsif hunk.old.size == old_count && hunk.new.size == new_count
          break
        else
          last = line == "\n" ? " " : line[0]   # editors strip a context line's space
          body = line == "\n" ? "\n" : line[1..]
          case last
          when " " then hunk.old << body
                        hunk.new << body
          when "-" then hunk.old << body
          when "+" then hunk.new << body
          else raise Error, "malformed hunk line: #{line.chomp}"
          end
        end
        i += 1
      end
      raise Error, "patch ends inside a hunk" if hunk.old.size != old_count || hunk.new.size != new_count
      [hunk, i]
    end

    # text with the hunks applied, in order.
    def apply(text, hunks, path)
      lines = text.lines
      delta = 0
      floor = 0
      hunks.each_with_index do |hunk, n|
        want = hunk.line + delta
        at = find(lines, hunk.old, want, floor)
        raise Error, "#{path}: hunk #{n + 1} does not match" unless at
        lines[at, hunk.old.size] = hunk.new
        delta = at - hunk.line + hunk.new.size - hunk.old.size
        floor = at + hunk.new.size
      end
      lines.join
    end

    def find(lines, old, want, floor)
      return want.clamp(floor, lines.size) if old.empty?
      last = lines.size - old.size
      (0..lines.size).each do |distance|
        [want - distance, want + distance].uniq.each do |at|
          return at if at >= floor && at <= last && lines[at, old.size] == old
        end
      end
      nil
    end

    # Applies one patch to texts ({ path => text }), changing it only when
    # every hunk applies. Returns the paths it changed.
    def apply_patch!(changes, texts)
      result = {}
      changes.each do |change|
        text = result[change.path] || texts[change.path]
        raise Error, "#{change.path}: no such script" unless text
        result[change.path] = apply(text, change.hunks, change.path)
      end
      texts.merge!(result)
      result.keys
    end

    # In the game, from preload.rb: patch $RGSS_SCRIPTS, and the plugins when
    # Essentials loads them. Logs each patch's outcome.
    def apply_to_game(files)
      patches = files.sort.filter_map do |file|
        [File.basename(file), parse(File.binread(file))]
      rescue Error => e
        R36S.log("patches/#{File.basename(file)} not applied: #{e.message}")
        nil
      end
      return if patches.empty?
      texts = script_texts($RGSS_SCRIPTS || [])
      plugins = plugin_files_for(patches)
      plugins.each { |path, (data, index)| texts[path] = plugin_text(data, index) }
      original = texts.dup
      patches.each do |name, changes|
        changed = apply_patch!(changes, texts)
        R36S.log("patches/#{name} applied: #{changed.join(', ')}")
      rescue Error => e
        R36S.log("patches/#{name} not applied: #{e.message}")
      end
      texts.each do |path, text|
        next if text.equal?(original[path])
        if path.start_with?("Plugins/")
          PluginLoad.changed[plugins[path][1]] = [original[path], text]
        else
          $RGSS_SCRIPTS[path[8, 4].to_i][3] = text
        end
      end
      PluginLoad.install unless PluginLoad.changed.empty?
    end

    # { path => [plugin data, index] } for the plugin files that patches name:
    # only those are inflated, out of hundreds.
    def plugin_files_for(patches)
      named = patches.flat_map { |_name, changes| changes.map(&:path) }.grep(/\APlugins\//)
      return {} if named.empty? || !File.exist?(PLUGIN_FILE)
      data = load_data(PLUGIN_FILE)
      plugin_files(data).slice(*named).transform_values { |index| [data, index] }
    end

    # Hands Essentials its plugins with the patched code.
    module PluginLoad
      def self.changed
        @changed ||= {}
      end

      def self.install
        PluginManager.singleton_class.prepend(self)
      end

      private

      def load_data(path, *rest)
        data = super
        return data unless path.to_s.b.tr("\\", "/").end_with?(PLUGIN_FILE)
        PluginLoad.changed.each do |(i, j), (before, after)|
          entry = data.dig(i, 2, j)
          if entry && Patcher.utf8(Zlib::Inflate.inflate(entry[1])) == before
            entry[1] = Zlib::Deflate.deflate(after)
          else
            R36S.log("plugin #{data.dig(i, 0)} changed since the game started; its patch was not applied")
          end
        end
        data
      end
    end
  end
end
