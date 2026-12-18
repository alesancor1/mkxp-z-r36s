require "helper"
require "zlib"

# A game as mkxp-z presents it to preload.rb: scripts decoded in
# $RGSS_SCRIPTS, and Essentials-style plugins in Data/PluginScripts.rxdata.
GAME = Dir.mktmpdir("r36s-game-")
Minitest.after_run { FileUtils.rm_rf(GAME) }
Dir.chdir(GAME)
FileUtils.mkdir_p("Data")
PATCHED = Zlib::Deflate.deflate("def plugin_value\r\n  1\r\nend\r\n")
UNPATCHED = Zlib::Deflate.deflate("def other_plugin_value\r\n  4\r\nend\r\n")
File.binwrite("Data/PluginScripts.rxdata",
              Marshal.dump([["Some/Plugin", { name: "x" }, [["main.rb", PATCHED], ["other.rb", UNPATCHED]]]]))
$RGSS_SCRIPTS = [[1, "Main", "", "def main_value\n  1\nend\n"], [2, "Other", "", "other\n"]]

module Kernel
  private

  def load_data(path) # mkxp-z's
    Marshal.load(File.binread(path))
  end
end

# What the patcher inflates at startup.
INFLATED = []
module RecordInflate
  def inflate(data)
    INFLATED << data
    super
  end
end
Zlib::Inflate.singleton_class.prepend(RecordInflate)

LOG = TestPort.capture do
  TestPort.load([], {
    "0001-main.patch" => "--- a/Scripts/0000_Main.rb\n+++ b/Scripts/0000_Main.rb\n" \
                         "@@ -1,3 +1,3 @@\n def main_value\n-  1\n+  2\n end\n",
    "0002-plugin.patch" => "--- a/Plugins/Some_Plugin/main.rb\n+++ b/Plugins/Some_Plugin/main.rb\n" \
                           "@@ -1,3 +1,3 @@\n def plugin_value\r\n-  1\r\n+  3\r\n end\r\n",
    "0003-other-version.patch" => "--- a/Scripts/0001_Other.rb\n+++ b/Scripts/0001_Other.rb\n" \
                                  "@@ -1 +1 @@\n-something else\n+x\n"
  })
end
INFLATED_AT_START = INFLATED.dup

# Essentials, defined by the game's scripts after preload.rb ran.
module PluginManager
  def self.runPlugins
    load_data("Data/PluginScripts.rxdata").each do |_name, _meta, scripts|
      scripts.each { |_file, code| eval(Zlib::Inflate.inflate(code), TOPLEVEL_BINDING) }
    end
  end
end

class PreloadPatchesTest < Minitest::Test
  def test_patches_scripts_before_they_run
    assert_equal "def main_value\n  2\nend\n", $RGSS_SCRIPTS[0][3]
    assert_match(%r{patches/0001-main.patch applied: Scripts/0000_Main.rb}, LOG)
  end

  def test_skips_a_patch_that_does_not_match
    assert_equal "other\n", $RGSS_SCRIPTS[1][3]
    assert_match(%r{patches/0003-other-version.patch not applied: Scripts/0001_Other.rb: hunk 1 does not match}, LOG)
  end

  def test_patches_plugins_when_essentials_loads_them
    PluginManager.runPlugins
    assert_equal 3, plugin_value
    assert_equal 4, other_plugin_value
  end

  def test_inflates_only_the_plugin_files_it_patches
    assert_includes INFLATED_AT_START, PATCHED
    refute_includes INFLATED_AT_START, UNPATCHED
  end
end
