# A scenario's setup for the emulator's bed (engine/test/emulator/README.md):
# a Pokémon in the party, following the player from the first map frame, as
# Following Pokemon EX has it: BED_FOLLOWER=SPECIES (default PIKACHU), level
# 10. As FollowingPkmn.start_following does with an event of the map, the
# follower is made from an event, here one of its own that isn't on the map.
module R36SBedFollower
  SPECIES = ENV.fetch("BED_FOLLOWER", "PIKACHU").to_sym
  @done = false

  def self.setup
    return if @done
    @done = true
    $player.party << Pokemon.new(SPECIES, 10) if $player.party.empty?
    rpg = RPG::Event.new($game_player.x, $game_player.y)
    rpg.id = 999
    rpg.name = "FollowerPkmn"
    template = Game_Event.new($game_map.map_id, rpg, $game_map)
    $game_temp.followers.add_follower(template, "FollowingPkmn", FollowingPkmn::FOLLOWER_COMMON_EVENT)
    $PokemonGlobal.follower_toggled = true
    FollowingPkmn.refresh(false)
    event = FollowingPkmn.get_event
    $stdout.puts("[bed] follower #{SPECIES}: active #{FollowingPkmn.active?}, " \
                 "#{event.class} #{event&.character_name.inspect} at #{event&.x},#{event&.y}")
  end
end

# Scene_Map#update takes no arguments: this one makes no objects, for
# allocs.txt
Scene_Map.prepend(Module.new do
  def update
    R36SBedFollower.setup if R36SBed.started
    super
  end
end)
