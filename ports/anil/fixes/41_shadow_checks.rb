# Whether a character casts a shadow (Overworld Shadows EX) is worked out
# again whenever it takes a step or its transparency is set, and the
# followers' transparency is set on every frame. Each time, the check
# compiled a regular expression for each of the 25-odd names in its
# blacklists, about 0.9 ms an event on the R36S. Now each blacklist is
# compiled once, into one expression matching where one of its names would;
# the check is otherwise the same, in the same order.
module R36S
  module ShadowChecks
    # Overworld Shadows EX's Game_Character#shows_shadow?, as
    # instructions_crc sees it
    STOCK = 0xc2671626
    EXACT = {}
    NO_CASE = {}

    # What /#{text}/ and /#{text}/i compile to
    def self.exact(text)
      EXACT[text] ||= Regexp.new(text.to_s)
    end

    def self.no_case(text)
      NO_CASE[text] ||= Regexp.new(text.to_s, Regexp::IGNORECASE)
    end

    # One expression matching wherever one of list's would, for any?: the
    # list's own, rebuilt if it changes
    UNIONS = {}

    def self.union(list, ignore_case)
      entry = UNIONS[[list.object_id, ignore_case]]
      return entry[1] if entry && entry[0] == list
      union = Regexp.union(list.map { |e| ignore_case ? no_case(e) : exact(e) })
      UNIONS[[list.object_id, ignore_case]] = [list.map(&:dup), union]
      union
    end

    def shows_shadow?(recalc = false)
      return @shows_shadow if !recalc
      return false if nil_or_empty?(self.character_name) || self.transparent
      if OWShadowSettings::CASE_SENSITIVE_BLACKLISTS
        return false if self.character_name[ShadowChecks.union(OWShadowSettings::SHADOWLESS_CHARACTER_NAME, false)]
        return false if self.respond_to?(:name) && self.name[ShadowChecks.union(OWShadowSettings::SHADOWLESS_EVENT_NAME, false)]
      else
        return false if self.character_name[ShadowChecks.union(OWShadowSettings::SHADOWLESS_CHARACTER_NAME, true)]
        return false if self.respond_to?(:name) && self.name[ShadowChecks.union(OWShadowSettings::SHADOWLESS_EVENT_NAME, false)]
      end
      terrain = $game_map.terrain_tag(self.x, self.y)
      return false if OWShadowSettings::SHADOWLESS_TERRAIN_NAME.any? { |e| terrain == e } if terrain
      return true
    end
  end
end

if defined?(OWShadowSettings) && Game_Character.method_defined?(:shows_shadow?) &&
   Game_Character.instance_method(:shows_shadow?).owner == Game_Character &&
   R36S.instructions_crc(Game_Character, :shows_shadow?) == R36S::ShadowChecks::STOCK
  Game_Character.prepend(R36S::ShadowChecks)
  R36S.log("shadow checks fix applied")
else
  R36S.log("shadow checks fix skipped: Overworld Shadows EX missing or changed")
end
