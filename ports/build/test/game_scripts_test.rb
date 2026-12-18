require "minitest/autorun"
require "fileutils"
require "open3"
require "tmpdir"
require "zlib"

# ports/build/game-scripts.rb: a game's scripts in a git repository, with a
# port's patches.
class GameScriptsTest < Minitest::Test
  TOOL = File.expand_path("../game-scripts.rb", __dir__)

  def setup
    @dir = Dir.mktmpdir("r36s-scripts-")
    @game = make_game("a\nb\nc\n")
    @out = File.join(@dir, "scripts")
  end

  def teardown
    FileUtils.rm_rf(@dir)
  end

  def make_game(main)
    game = File.join(@dir, "game-#{main.hash.abs}")
    FileUtils.mkdir_p(File.join(game, "Data"))
    File.write(File.join(game, "Game.ini"), "[Game]\r\nScripts=Data\\Scripts.rxdata\r\n")
    scripts = [[1, "Main", Zlib::Deflate.deflate(main)]]
    File.binwrite(File.join(game, "Data/Scripts.rxdata"), Marshal.dump(scripts))
    plugins = [["Plugin", {}, [["x.rb", Zlib::Deflate.deflate("p\r\n")]]]]
    File.binwrite(File.join(game, "Data/PluginScripts.rxdata"), Marshal.dump(plugins))
    game
  end

  def run_tool(*args)
    Open3.capture2e("ruby", TOOL, *args)
  end

  def git(*args)
    Open3.capture2("git", "-C", @out, *args).first
  end

  def main_script
    File.read(File.join(@out, "Scripts/0000_Main.rb"))
  end

  def test_decompiles_the_scripts_into_a_repository
    output, status = run_tool(@game, @out)
    assert status.success?, output
    assert_equal "a\nb\nc\n", main_script
    assert_equal "p\r\n", File.binread(File.join(@out, "Plugins/Plugin/x.rb"))
    assert_equal "original scripts\n", git("log", "--format=%s")
    assert_empty git("status", "--porcelain")
  end

  def test_a_diff_there_is_a_patch_for_the_next_build
    run_tool(@game, @out)
    File.write(File.join(@out, "Scripts/0000_Main.rb"), "a\nB\nc\n")
    patch = File.join(@dir, "0001-b.patch")
    File.write(patch, git("diff"))

    output, status = run_tool(@game, @out, patch)   # the edit is not saved yet: kept
    assert status.success?, output
    assert_match(%r{0001-b.patch applies: Scripts/0000_Main.rb}, output)
    assert_match(/kept as it is/, output)
    assert_equal "a\nB\nc\n", main_script

    git("checkout", "--", ".")
    output, status = run_tool(@game, @out, patch)
    assert status.success?, output
    assert_equal "a\nB\nc\n", main_script
    assert_equal "0001-b.patch\noriginal scripts\n", git("log", "--format=%s")
    assert_empty git("status", "--porcelain")
  end

  def test_a_patch_that_does_not_apply_is_skipped
    patch = File.join(@dir, "0001-x.patch")
    File.write(patch, "--- a/Scripts/0000_Main.rb\n+++ b/Scripts/0000_Main.rb\n@@ -1 +1 @@\n-other\n+x\n")
    output, status = run_tool(@game, @out, patch)
    refute status.success?
    assert_match(/0001-x.patch does not apply/, output)
    assert_equal "a\nb\nc\n", main_script
    assert_equal "original scripts\n", git("log", "--format=%s")
  end
end
