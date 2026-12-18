# Decompiles a game's scripts into a git repository, as the console runs them
# with a port's patches (engine/runtime/patcher.rb): the first commit holds the
# scripts as the game ships them, then comes one commit per patch that applies,
# in name order. Files are named as patches name them: edit them, and
# `git diff` is a new patch. `make <port> DEV=1` runs it in the build container:
#
#   game-scripts.rb <game dir> <out dir> [<patch>...]
#
# Exits 1 when a patch does not apply. A repository with uncommitted changes
# is left as it is, so that unsaved edits are never lost.
require "fileutils"
require "open3"
require_relative "../../engine/runtime/patcher"

Patcher = R36S::Patcher

def game_texts(game)
  ini = File.join(game, "Game.ini")
  scripts = "Data/Scripts.rxdata"
  if File.exist?(ini)
    line = File.binread(ini).lines.find { |l| l.match?(/\AScripts\s*=/i) }
    scripts = line.split("=", 2)[1].strip.tr("\\", "/") if line
  end
  texts = Patcher.script_texts(Marshal.load(File.binread(File.join(game, scripts))))
  plugins = File.join(game, Patcher::PLUGIN_FILE)
  if File.exist?(plugins)
    data = Marshal.load(File.binread(plugins))
    Patcher.plugin_files(data).each { |path, index| texts[path] = Patcher.plugin_text(data, index) }
  end
  texts
end

def git(out, *args)
  system("git", "-C", out, "-c", "user.name=r36s", "-c", "user.email=r36s@localhost", *args, exception: true)
end

def write(out, texts, paths)
  paths.each do |path|
    file = File.join(out, path)
    FileUtils.mkdir_p(File.dirname(file))
    File.binwrite(file, texts[path])
  end
end

def unsaved_edits?(out)
  return false unless File.directory?(File.join(out, ".git"))
  status, = Open3.capture2("git", "-C", out, "status", "--porcelain")
  !status.empty?
end

game, out, *patches = ARGV
unless game && out
  warn File.read(__FILE__).lines.take_while { |l| l.start_with?("#") }.map { |l| l.sub(/\A# ?/, "") }.join
  exit 2
end
texts = game_texts(game)
keep = unsaved_edits?(out)
unless keep
  FileUtils.rm_rf(out)
  write(out, texts, texts.keys)
  git(out, "init", "-q")
  git(out, "config", "core.autocrlf", "false")
  git(out, "add", "-A")
  git(out, "commit", "-q", "-m", "original scripts")
end
failed = false
patches.sort_by { |patch| File.basename(patch) }.each do |patch|
  name = File.basename(patch)
  changed = Patcher.apply_patch!(Patcher.parse(File.binread(patch)), texts)
  puts "#{name} applies: #{changed.join(', ')}"
  next if keep
  write(out, texts, changed)
  git(out, "add", "-A")
  git(out, "commit", "-q", "--allow-empty", "-m", name)
rescue Patcher::Error => e
  puts "#{name} does not apply: #{e.message}"
  failed = true
end
if keep
  puts "#{out} kept as it is: it has unsaved edits (save them as a patch, or discard them)"
else
  puts "#{texts.size} scripts in #{out}"
end
exit(1) if failed
