# The parts of an Essentials map frame the profiler (a "profile" file in the
# port folder) times, as parts of scene (Scene_Map#update):
#
#   interpreter   every event script, the map's and parallel processes: it
#                 overlaps maps and events
#   maps          Scene_Map#updateMaps: the maps on screen and their events
#   events        Game_Event#update, the followers' included
#   player        Game_Player#update, followers included
#   followers     Game_FollowerFactory#update
#   steps         the handlers run when a character ends a step, in events
#                 or player, whichever took it
#   spritesets    Scene_Map#updateSpritesets, with the five below
#   tilemap       TilemapRenderer#update
#   characters    Sprite_Character#update, the player's sprite included
#   animations    AnimationSprite#update: grass rustling, dust, emotes
#   global        Spriteset_Global#update: the player's and followers' sprites
#   frame_update  the :on_frame_update handlers
module R36S
  # The Essentials event handlers timed, and their labels
  PROFILED_EVENTS = { on_frame_update: :frame_update, on_step_taken: :steps, on_player_step_taken: :steps,
                      on_player_step_taken_can_transfer: :steps }.freeze
end

R36S.profile do |p|
  p.wrap(Interpreter, :update, :interpreter) if defined?(Interpreter)
  p.wrap(Scene_Map, :updateMaps, :maps) if defined?(Scene_Map)
  p.wrap(Game_Event, :update, :events) if defined?(Game_Event)
  p.wrap(Game_Player, :update, :player) if defined?(Game_Player)
  p.wrap(Game_FollowerFactory, :update, :followers) if defined?(Game_FollowerFactory)
  p.label(:steps)
  p.wrap(Scene_Map, :updateSpritesets, :spritesets) if defined?(Scene_Map)
  p.wrap(TilemapRenderer, :update, :tilemap) if defined?(TilemapRenderer)
  p.wrap(Sprite_Character, :update, :characters) if defined?(Sprite_Character)
  p.wrap(AnimationSprite, :update, :animations) if defined?(AnimationSprite)
  p.wrap(Spriteset_Global, :update, :global) if defined?(Spriteset_Global)
  p.label(:frame_update)
  if defined?(EventHandlers) && EventHandlers.respond_to?(:trigger)
    EventHandlers.singleton_class.prepend(Module.new do
      def trigger(event, *args)
        label = R36S::PROFILED_EVENTS[event]
        return super unless label
        start = R36S::Profiler.now
        begin
          super
        ensure
          R36S::Profiler.time[label] += R36S::Profiler.now - start
        end
      end
    end)
  end
end
