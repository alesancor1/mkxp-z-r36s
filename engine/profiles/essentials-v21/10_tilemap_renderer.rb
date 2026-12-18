# Pokémon Essentials v21 draws the map with one sprite per tile and layer
# (TilemapRenderer, ~660 sprites). Two of its per-frame updates are redundant;
# skipping them leaves every sprite exactly as before:
#
# - A tile's z depends on its row on screen, not on the pixel scroll offset,
#   yet z was recomputed for all tiles on every frame of vertical scrolling.
#   Now only when rows shift, the bridge state changes or on full refreshes.
# - Tiles without a graphic are invisible; their position and z are updated
#   when they get a graphic again (refresh_tile sets the bitmap first).
module R36S
  module TilemapRendererFix
    def check_if_screen_moved
      z_stale = @screen_moved_vertically   # set by a bridge state change
      tile_offset_y = @tile_offset_y
      full_refresh = super
      @screen_moved_vertically = z_stale || full_refresh || @tile_offset_y != tile_offset_y
      full_refresh
    end

    def refresh_tile_coordinates(tile, x, y)
      super if tile.visible
    end

    def refresh_tile_z(tile, map, y, layer, tile_id)
      super if tile.visible
    end
  end
end

if defined?(TilemapRenderer) &&
   %i[check_if_screen_moved refresh_tile_coordinates refresh_tile_z].all? { |m| TilemapRenderer.method_defined?(m) }
  TilemapRenderer.prepend(R36S::TilemapRendererFix)
  R36S.log("tilemap fix applied")
else
  R36S.log("tilemap fix skipped: TilemapRenderer differs from Essentials v21")
end
