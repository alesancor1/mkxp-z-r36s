# Pokémon Essentials v21 draws the map with one sprite per tile and layer
# (TilemapRenderer, ~660 sprites) and goes through all of them every frame.
# Three of its updates are redundant; skipping them leaves every sprite
# exactly as before:
#
# - A tile's z depends on its row on screen, not on the pixel scroll offset,
#   yet z was recomputed for all tiles on every frame of vertical scrolling.
#   Now only when rows shift, the bridge state changes or on full refreshes.
# - Tiles without a graphic are invisible; their position and z are updated
#   when they get a graphic again (refresh_tile sets the bitmap first).
# - When the screen scrolls, the tile sprites move with it and keep showing
#   the same map tiles, but those that go round to the other edge; yet the
#   renderer read every tile of the map on screen again, each frame, to find
#   them unchanged, and set both coordinates of each, also when the screen
#   moved along one axis. Now, when nothing they come from has changed (the
#   maps on screen, their tile data, the tone and color, the viewport, the
#   bridge state), only the tiles that came into view are read; the others
#   that are shown are moved along the axes the screen moved on, all by the
#   same amount and in one call to the engine (Sprite.r36s_offset_all, patch
#   0012), and the animated ones animated. Any write to any Table counts as a change to the
#   tile data. This part needs the renderer's update, check_if_screen_moved
#   and tile placement as Essentials v21.1 ships them, which their compiled
#   instructions show.
# - Reading a tile that comes into view (refresh_tile) goes through the
#   map's terrain tags, autotiles and tileset each time, though for a given
#   map tile it always gives the same: so the first time each map tile is
#   read, what refresh_tile gave the tile sprite is kept, and given again the
#   next times, until the next full update or a change of the map's tileset.
#   This also needs refresh_tile and the methods it calls as Essentials v21.1
#   has them.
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

  # Writes to any Table, counted: a map's tile data is a Table.
  module TableWrites
    COUNT = [0]

    def []=(*args)
      COUNT[0] += 1
      super
    end

    def resize(*args)
      COUNT[0] += 1
      super
    end
  end

  module TilemapRendererScroll
    # Essentials v21.1's own methods, as instructions_crc sees them. The work
    # of the last two is done here, inline.
    STOCK = { update: 0x25529cf5, check_if_screen_moved: 0xdd1cb63a,
              refresh_tile_coordinates: 0xa25f4de8, refresh_tile_z: 0x199e143f }.freeze
    # The methods that read a tile from the map, as Essentials v21.1 has them,
    # for r36s_refresh to repeat what they did
    CACHE_STOCK = [["TilemapRenderer", :refresh_tile, 0xb852202d],
                   ["TilemapRenderer", :refresh_tile_bitmap, 0x1dedae4d],
                   ["TilemapRenderer", :refresh_tile_src_rect, 0x1516eb0f],
                   ["TilemapRenderer::TileSprite", :set_bitmap, 0x98add792],
                   ["TilemapRenderer::TilesetBitmaps", :set_src_rect, 0xf04926f3],
                   ["TilemapRenderer::TilesetBitmaps", :[], 0xa8f7a0ce],
                   ["TilemapRenderer::AutotileBitmaps", :animated?, 0xa25fd337],
                   ["TilemapRenderer::AutotileBitmaps", :frame_count, 0x5d188ab0]].freeze

    class << self
      attr_accessor :cache   # whether r36s_refresh repeats refresh_tile's work
    end

    def update
      if r36s_scroll_only?
        r36s_scroll
      else
        writes = TableWrites::COUNT[0]
        super
        r36s_record(writes)
      end
    end

    private

    # Whether, of everything update reads, only the screen position changed
    # since the last update, and every map on screen moved with it.
    def r36s_scroll_only?
      return false if !@r36s_maps || @need_refresh || @old_tone != @tone || @old_color != @color
      return false if @viewport.ox != @old_viewport_ox || @viewport.oy != @old_viewport_oy
      return false if $PokemonGlobal.bridge != @bridge || @current_map_id != $game_map.map_id
      return false if TableWrites::COUNT[0] != @r36s_writes
      maps = $map_factory.maps
      return false if maps.size != @r36s_maps.size
      display_x = ($game_map.display_x.to_f / Game_Map::X_SUBPIXELS).round
      display_y = ($game_map.display_y.to_f / Game_Map::Y_SUBPIXELS).round
      shift_x = ((display_x / TilemapRenderer::SOURCE_TILE_WIDTH) * TilemapRenderer::ZOOM_X) - @tile_offset_x
      shift_y = ((display_y / TilemapRenderer::SOURCE_TILE_HEIGHT) * TilemapRenderer::ZOOM_Y) - @tile_offset_y
      maps.each_with_index do |map, k|
        seen = @r36s_maps[k]
        return false unless seen[0].equal?(map) && seen[1].equal?(map.data) &&
                            seen[2] == map.width && seen[3] == map.height &&
                            r36s_tile_x(map) - seen[4] == shift_x && r36s_tile_y(map) - seen[5] == shift_y
      end
      true
    end

    # update's work when r36s_scroll_only? holds. The tile sprites move with
    # the screen and keep showing the same map tiles, so only the shown ones
    # are moved and the animated ones animated, but for those
    # check_if_screen_moved took round to the other edge: those are read
    # from the map again. (check_if_screen_moved asks for a full refresh
    # only when the map changes.)
    def r36s_scroll
      @tilesets.update
      @autotiles.update
      @screen_moved = false
      @screen_moved_vertically = false
      pixel_x = @pixel_offset_x
      pixel_y = @pixel_offset_y
      shift_x = -@tile_offset_x
      shift_y = -@tile_offset_y
      check_if_screen_moved
      shift_x += @tile_offset_x
      shift_y += @tile_offset_y
      animate = @autotiles.changed
      @r36s_maps = []
      ranges = $map_factory.maps.map { |map| [map, r36s_range(map)] }
      places = r36s_places(shift_x, shift_y) if shift_x != 0 || shift_y != 0
      r36s_animate(animate) if animate || places
      r36s_move(shift_x, shift_y, pixel_x, pixel_y, places)
      r36s_wrapped(ranges, places) if places
      @need_refresh = false
      @autotiles.changed = false
    end

    # The next frame of the animated tiles' autotiles, if animate; and those
    # that went round to the other edge out of the list
    def r36s_animate(animate)
      tiles = @r36s_animated
      kept = 0
      k = 0
      while k < tiles.size
        tile = tiles[k]
        k += 1
        next if tile.need_refresh
        refresh_tile_frame(tile, tile.tile_id) if animate
        tiles[kept] = tile
        kept += 1
      end
      tiles.pop(tiles.size - kept) if kept < tiles.size
    end

    # The shown tiles' new places. Those that stay on screen move with it,
    # all by the same amount, as refresh_tile_coordinates places them (x is
    # the column times the tile width, less @pixel_offset_x), and those whose
    # z depends on their row (refresh_tile_z) by the rows it moved. Those
    # check_if_screen_moved took round to the other edge, at places, leave
    # the sets (identity hashes, tile => true), for r36s_wrapped to read
    # again.
    def r36s_move(shift_x, shift_y, pixel_x, pixel_y, places)
      if places
        k = 0
        while k < places.size
          @tiles[places[k]][places[k + 1]].each do |tile|
            @r36s_shown.delete(tile)
            @r36s_rowz.delete(tile)
          end
          k += 2
        end
      end
      dx = pixel_x - @pixel_offset_x - (shift_x * TilemapRenderer::DISPLAY_TILE_WIDTH)
      dy = pixel_y - @pixel_offset_y - (shift_y * TilemapRenderer::DISPLAY_TILE_HEIGHT)
      r36s_offset(@r36s_shown.keys, dx, dy, 0) if dx != 0 || dy != 0
      r36s_offset(@r36s_rowz.keys, 0, 0, -shift_y * TilemapRenderer::SOURCE_TILE_HEIGHT) if shift_y != 0
    end

    # Moves each sprite in sprites by dx, dy and dz: in one call to the engine
    # where it has Sprite.r36s_offset_all (patch 0012)
    def r36s_offset(sprites, dx, dy, dz)
      return Sprite.r36s_offset_all(sprites, dx, dy, dz) if Sprite.respond_to?(:r36s_offset_all)

      sprites.each do |sprite|
        sprite.x += dx if dx != 0
        sprite.y += dy if dy != 0
        sprite.z += dz if dz != 0
      end
    end

    # Where the tile sprites check_if_screen_moved took round to the other
    # edge are in @tiles, as i, j, i, j...
    def r36s_places(shift_x, shift_y)
      count_x = @tiles_horizontal_count
      count_y = @tiles_vertical_count
      wrapped_cols = r36s_wrapped_range(shift_x, count_x)
      wrapped_rows = r36s_wrapped_range(shift_y, count_y)
      places = []
      wrapped_cols&.each { |i| count_y.times { |j| places << i << j } }
      if wrapped_rows
        count_x.times do |i|
          next if wrapped_cols&.cover?(i)
          wrapped_rows.each { |j| places << i << j }
        end
      end
      places
    end

    # The tile sprites check_if_screen_moved took round to the other edge,
    # as update leaves them: refreshed from each map under them, in turn, or
    # cleared if none is.
    def r36s_wrapped(ranges, places)
      covered = {}.compare_by_identity
      ranges.each do |map, range|
        next unless range
        start_x, end_x, start_y, end_y, tile_x, tile_y = range
        data = map.data
        cache = TilemapRendererScroll.cache && r36s_cache(map)
        k = 0
        while k < places.size
          i = places[k]
          j = places[k + 1]
          k += 2
          next if i < start_x || i > end_x || j < start_y || j > end_y
          coord = @tiles[i][j]
          coord.each_with_index do |tile, layer|
            tile_id = data[i + tile_x, j + tile_y, layer]
            next unless tile.need_refresh || tile.tile_id != tile_id
            if cache
              r36s_refresh(cache, tile, i, j, map, layer, tile_id)
            else
              refresh_tile(tile, i, j, map, layer, tile_id)
            end
          end
          covered[coord] = true
        end
      end
      k = 0
      while k < places.size
        i = places[k]
        j = places[k + 1]
        k += 2
        coord = @tiles[i][j]
        if covered.key?(coord)
          coord.each { |tile| r36s_list(tile) }
        else
          coord.each do |tile|
            tile.set_bitmap("", 0, false, false, 0, nil)
            tile.shows_reflection = false
            tile.bridge           = false
          end
        end
      end
    end

    # What refresh_tile did to a tile sprite for each map tile of map: the
    # tile's data, bitmap and source rectangle, kept until the next full
    # update, or until the map's tileset changes
    def r36s_cache(map)
      key = [map.tileset_id, map.tileset_name, map.autotile_names]
      tables = [map.terrain_tags, map.priorities]
      kept = @r36s_cache[map]
      unless kept && kept[0] == key && kept[1][0].equal?(tables[0]) && kept[1][1].equal?(tables[1])
        kept = @r36s_cache[map] = [Marshal.load(Marshal.dump(key)), tables, {}]
      end
      kept[2]
    end

    # refresh_tile, as it was done for tile_id before: refresh_tile_bitmap
    # gave the tile sprite that map tile's data and bitmap through
    # set_bitmap, which also set its source rectangle to a whole tile, its
    # zoom to ZOOM_X/ZOOM_Y (1 here, as always for a tile sprite) and its
    # visibility; refresh_tile_src_rect then placed the source rectangle, by
    # the autotile's current frame for an autotile. TilemapRendererFix places
    # only visible tiles (refresh_tile_coordinates, refresh_tile_z).
    def r36s_refresh(cache, tile, i, j, map, layer, tile_id)
      seen = cache[tile_id]
      if seen && (seen[1] ? @autotiles : @tilesets)[seen[0]].equal?(seen[4])
        filename, autotile, animated, priority, bitmap, reflection, bridge, src_x, src_y = seen
        tile.bitmap = bitmap unless tile.bitmap.equal?(bitmap)
        tile.filename         = filename
        tile.tile_id          = tile_id
        tile.is_autotile      = autotile
        tile.animated         = animated
        tile.priority         = priority
        tile.shows_reflection = reflection
        tile.bridge           = bridge
        visible = !bitmap.nil?
        tile.visible = visible
        if autotile
          tile.src_rect.set(0, 0, TilemapRenderer::SOURCE_TILE_WIDTH, TilemapRenderer::SOURCE_TILE_HEIGHT)
          refresh_tile_src_rect(tile, tile_id)
        else
          tile.src_rect.set(src_x, src_y, TilemapRenderer::SOURCE_TILE_WIDTH, TilemapRenderer::SOURCE_TILE_HEIGHT)
        end
        if visible
          tile.x = (i * TilemapRenderer::DISPLAY_TILE_WIDTH) - @pixel_offset_x
          tile.y = (j * TilemapRenderer::DISPLAY_TILE_HEIGHT) - @pixel_offset_y
          source_height = TilemapRenderer::SOURCE_TILE_HEIGHT
          tile.z = if reflection
                     -100
                   elsif bridge && $PokemonGlobal.bridge > 0
                     0
                   elsif priority == 0
                     0
                   else
                     (j * source_height) + (priority * source_height) + source_height + 1
                   end
        end
        tile.need_refresh = false
        return
      end
      refresh_tile(tile, i, j, map, layer, tile_id)
      rect = tile.src_rect
      return if rect.width != TilemapRenderer::SOURCE_TILE_WIDTH || rect.height != TilemapRenderer::SOURCE_TILE_HEIGHT
      autotile = tile.is_autotile
      cache[tile_id] = [tile.filename, autotile, tile.animated, tile.priority, tile.bitmap, tile.shows_reflection,
                        tile.bridge, autotile ? nil : rect.x, autotile ? nil : rect.y]
    end

    # The indices of the columns (or rows) that went round when the tile
    # offset grew by shift: off the start onto the end, or the other way
    def r36s_wrapped_range(shift, count)
      return nil if shift == 0
      shift > 0 ? ((count - [shift, count].min)...count) : (0...[-shift, count].min)
    end

    # After a full update: the maps on screen, and the tile sprites shown or
    # animated
    def r36s_record(writes)
      @r36s_writes = writes
      @r36s_maps = []
      @r36s_cache = {}.compare_by_identity
      @r36s_shown = {}.compare_by_identity
      @r36s_rowz = {}.compare_by_identity
      @r36s_animated = []
      seen = {}.compare_by_identity
      $map_factory.maps.each do |map|
        range = r36s_range(map)
        next unless range
        start_x, end_x, start_y, end_y, = range
        start_x.upto(end_x) do |i|
          col = @tiles[i]
          start_y.upto(end_y) do |j|
            coord = col[j]
            next if seen.key?(coord)
            seen[coord] = true
            coord.each { |tile| r36s_list(tile) }
          end
        end
      end
    end

    # Lists tile if shown or animated, and if shown with a z that depends on
    # its row (refresh_tile_z): with a priority, no reflection, and no bridge
    # in use (a change of the bridge state takes a full update)
    def r36s_list(tile)
      if tile.visible
        @r36s_shown[tile] = true
        unless tile.priority == 0 || tile.shows_reflection || (tile.bridge && $PokemonGlobal.bridge > 0)
          @r36s_rowz[tile] = true
        end
      end
      @r36s_animated << tile if tile.animated
    end

    # Adds map to @r36s_maps, and returns the tile sprites that show it, as
    # update finds them (start_x, end_x, start_y, end_y), with the map tile
    # at the first sprite (tile_x, tile_y). nil if none does.
    def r36s_range(map)
      tile_x = r36s_tile_x(map)
      tile_y = r36s_tile_y(map)
      @r36s_maps << [map, map.data, map.width, map.height, tile_x, tile_y]
      start_x = [-tile_x, 0].max
      start_y = [-tile_y, 0].max
      end_x = [@tiles_horizontal_count - 1, map.width - tile_x - 1].min
      end_y = [@tiles_vertical_count - 1, map.height - tile_y - 1].min
      return nil if start_x > end_x || start_y > end_y || end_x < 0 || end_y < 0
      [start_x, end_x, start_y, end_y, tile_x, tile_y]
    end

    def r36s_tile_x(map)
      (map.display_x.to_f / Game_Map::X_SUBPIXELS).round / TilemapRenderer::DISPLAY_TILE_WIDTH
    end

    def r36s_tile_y(map)
      (map.display_y.to_f / Game_Map::Y_SUBPIXELS).round / TilemapRenderer::DISPLAY_TILE_HEIGHT
    end
  end
end

if defined?(TilemapRenderer) &&
   %i[check_if_screen_moved refresh_tile_coordinates refresh_tile_z].all? { |m| TilemapRenderer.method_defined?(m) }
  TilemapRenderer.prepend(R36S::TilemapRendererFix)
  R36S.log("tilemap fix applied")
  stock = R36S::TilemapRendererScroll::STOCK.reject { |m, crc| R36S.instructions_crc(TilemapRenderer, m) == crc }.keys
  # update must be the renderer's own, and the tile methods it does inline
  # only wrapped by TilemapRendererFix
  only_fixed = %i[refresh_tile_coordinates refresh_tile_z].all? do |m|
    method = TilemapRenderer.instance_method(m)
    method.owner == R36S::TilemapRendererFix && method.super_method&.owner == TilemapRenderer
  end
  # The setters it skips when they would set what is already there must be
  # mkxp-z's own, which change nothing then: those the game redefined
  redefined = lambda do |klass, *names|
    names.reject { |m| klass.method_defined?(m) && klass.instance_method(m).source_location.nil? }
         .map { |m| "#{klass}##{m}" }
  end
  tile_sprite = TilemapRenderer.const_defined?(:TileSprite, false) && TilemapRenderer::TileSprite
  if !stock.empty?
    R36S.log("tilemap scrolling fix skipped: #{stock.join(', ')} not as in Essentials v21.1")
  elsif TilemapRenderer.instance_method(:update).owner != TilemapRenderer || !only_fixed ||
        TilemapRenderer::ZOOM_X != 1 || TilemapRenderer::ZOOM_Y != 1 || !defined?(Table) ||
        !tile_sprite || !redefined.call(tile_sprite, :x, :y, :z, :x=, :y=, :z=, :visible).empty?
    R36S.log("tilemap scrolling fix skipped: the map is zoomed, or its methods are wrapped")
  else
    scroll = R36S::TilemapRendererScroll
    differ = scroll::CACHE_STOCK.filter_map do |owner_name, m, crc|
      owner = Object.const_get(owner_name) if Object.const_defined?(owner_name)
      next if owner && owner.method_defined?(m) && owner.instance_method(m).owner == owner &&
              R36S.instructions_crc(owner, m) == crc
      "#{owner_name}##{m}"
    end
    differ += redefined.call(tile_sprite, :bitmap, :bitmap=, :src_rect, :visible=) + redefined.call(Rect, :set)
    scroll.cache = differ.empty?
    Table.prepend(R36S::TableWrites)
    TilemapRenderer.prepend(scroll)
    if scroll.cache
      R36S.log("tilemap scrolling fix applied")
    else
      R36S.log("tilemap scrolling fix applied; tiles coming into view are read in full, as " \
               "#{differ.join(', ')} differ from Essentials v21.1 and mkxp-z")
    end
  end
else
  R36S.log("tilemap fix skipped: TilemapRenderer differs from Essentials v21")
end
