require "helper"

# Stand-ins: blacklists like Overworld Shadows EX's, and a Game_Character
# whose shows_shadow? isn't the script's (its fingerprint differs), so the
# fix must stand down.
module OWShadowSettings
  CASE_SENSITIVE_BLACKLISTS = false
  SHADOWLESS_EVENT_NAME = ["door", "Mart", ".sl", "Relic Stone"].freeze
  SHADOWLESS_CHARACTER_NAME = ["nil"].freeze
end

class Game_Character
  def shows_shadow?(_recalc = false)
    true
  end
end

TestPort.load(["ports/anil/fixes/41_shadow_checks.rb"])
LOG = TestPort.capture { R36S.apply_fixes }

class ShadowChecksFixTest < Minitest::Test
  NAMES = ["door", "EV001", "Mart clerk", "xsl", ".sl", "Relic Stone", "relic stone", "DOOR", "", "Nil", "nil_char"].freeze

  def test_stands_down_unless_shows_shadow_is_the_scripts
    assert_match(/shadow checks fix skipped/, LOG)
  end

  def test_unions_match_where_one_of_the_names_would
    exact = R36S::ShadowChecks.union(OWShadowSettings::SHADOWLESS_EVENT_NAME, false)
    no_case = R36S::ShadowChecks.union(OWShadowSettings::SHADOWLESS_CHARACTER_NAME, true)
    NAMES.each do |name|
      assert_equal(OWShadowSettings::SHADOWLESS_EVENT_NAME.any? { |e| name[/#{e}/] }, !name[exact].nil?, name)
      assert_equal(OWShadowSettings::SHADOWLESS_CHARACTER_NAME.any? { |e| name[/#{e}/i] }, !name[no_case].nil?, name)
    end
  end

  def test_a_changed_list_gets_a_new_union
    list = ["door"]
    R36S::ShadowChecks.union(list, false)
    list << "Mart"
    assert "Mart"[R36S::ShadowChecks.union(list, false)]
  end
end
