require "helper"
require_relative "../runtime/patcher"

# engine/runtime/patcher.rb: git diff output applied to script texts.
class PatcherTest < Minitest::Test
  P = R36S::Patcher

  SCRIPT = (1..12).map { |n| "line #{n}\n" }.join

  def patch(path, *hunks, from: "a/#{path}", to: "b/#{path}")
    "diff --git #{from} #{to}\nindex 1111111..2222222 100644\n--- #{from}\n+++ #{to}\n#{hunks.join}"
  end

  def apply(text, patch_text, path = "Scripts/0001_Main.rb")
    texts = { path => text }
    P.apply_patch!(P.parse(patch_text), texts)
    texts[path]
  end

  def test_applies_a_hunk
    hunk = "@@ -4,3 +4,3 @@\n line 4\n-line 5\n+line five\n line 6\n"
    assert_equal SCRIPT.sub("line 5\n", "line five\n"), apply(SCRIPT, patch("Scripts/0001_Main.rb", hunk))
  end

  def test_finds_a_hunk_that_moved
    hunk = "@@ -4,3 +4,3 @@\n line 4\n-line 5\n+line five\n line 6\n"
    moved = "extra\nextra\n" + SCRIPT
    assert_equal moved.sub("line 5\n", "line five\n"), apply(moved, patch("Scripts/0001_Main.rb", hunk))
  end

  def test_later_hunks_follow_earlier_ones
    first = "@@ -1,2 +1,4 @@\n line 1\n+new a\n+new b\n line 2\n"
    second = "@@ -10,3 +12,2 @@\n line 10\n-line 11\n line 12\n"
    expected = SCRIPT.sub("line 1\n", "line 1\nnew a\nnew b\n").sub("line 11\n", "")
    assert_equal expected, apply(SCRIPT, patch("Scripts/0001_Main.rb", first, second))
  end

  def test_keeps_windows_line_endings
    text = SCRIPT.gsub("\n", "\r\n")
    hunk = "@@ -4,3 +4,3 @@\n line 4\r\n-line 5\r\n+line five\r\n line 6\r\n"
    assert_equal text.sub("line 5\r\n", "line five\r\n"), apply(text, patch("Scripts/0001_Main.rb", hunk))
  end

  def test_handles_a_missing_final_newline
    text = "a\nb"
    hunk = "@@ -1,2 +1,2 @@\n a\n-b\n\\ No newline at end of file\n+c\n\\ No newline at end of file\n"
    assert_equal "a\nc", apply(text, patch("Scripts/0001_Main.rb", hunk))
  end

  def test_reads_quoted_paths
    path = "Plugins/Misc Scripts Añil/000_x.rb"
    quoted = patch(path, "@@ -1 +1 @@\n-line 1\n+line one\n",
                   from: '"a/Plugins/Misc Scripts A\\303\\261il/000_x.rb"',
                   to: '"b/Plugins/Misc Scripts A\\303\\261il/000_x.rb"')
    assert_equal SCRIPT.sub("line 1\n", "line one\n"), apply(SCRIPT, quoted, path)
  end

  def test_inserts_without_context
    hunk = "@@ -2,0 +3 @@\n+inserted\n"
    assert_equal SCRIPT.sub("line 2\n", "line 2\ninserted\n"), apply(SCRIPT, patch("Scripts/0001_Main.rb", hunk))
  end

  def test_applies_whole_or_not_at_all
    texts = { "Scripts/0001_A.rb" => SCRIPT, "Scripts/0002_B.rb" => SCRIPT }
    good = patch("Scripts/0001_A.rb", "@@ -1 +1 @@\n-line 1\n+changed\n")
    bad = patch("Scripts/0002_B.rb", "@@ -1 +1 @@\n-not there\n+changed\n")
    error = assert_raises(P::Error) { P.apply_patch!(P.parse(good + bad), texts) }
    assert_match(/0002_B.rb: hunk 1 does not match/, error.message)
    assert_equal [SCRIPT, SCRIPT], texts.values
  end

  def test_rejects_new_files_and_unknown_scripts
    new_file = "--- /dev/null\n+++ b/Scripts/0009_New.rb\n@@ -0,0 +1 @@\n+x\n"
    assert_raises(P::Error) { P.parse(new_file) }
    unknown = patch("Scripts/0009_Other.rb", "@@ -1 +1 @@\n-line 1\n+x\n")
    error = assert_raises(P::Error) { P.apply_patch!(P.parse(unknown), {}) }
    assert_match(/no such script/, error.message)
  end

  def test_names_scripts_as_extracted
    assert_equal "Scripts/0007_[[ Main ]].rb", P.script_path(7, "[[ Main ]]")
    assert_equal "Scripts/0426_a_b_.rb", P.script_path(426, "a/b:")
    assert_equal "Plugins/Barra Dominantes_Bosses/sub/x.rb", P.plugin_path("Barra Dominantes/Bosses", "sub\\x.rb")
  end

  # RPG Maker XP saved names without an encoding; some are not even UTF-8.
  def test_matches_names_saved_as_binary
    scripts = [[1, "Añil".b, "", "line 1\n"], [2, "Ma\xF1ana:".b, "", "line 1\n"]]
    texts = P.script_texts(scripts)
    hunk = "@@ -1 +1 @@\n-line 1\n+changed\n"
    both = patch("x", hunk, from: '"a/Scripts/0000_A\\303\\261il.rb"', to: '"b/Scripts/0000_A\\303\\261il.rb"') +
           patch("x", hunk, from: '"a/Scripts/0001_Ma\\361ana_.rb"', to: '"b/Scripts/0001_Ma\\361ana_.rb"')
    assert_equal 2, P.apply_patch!(P.parse(both), texts).size
  end
end
