require "helper"
require "rbconfig"

# A stand-in for Essentials v21's TilemapRenderer with the same interface. Like
# the original, check_if_screen_moved flags vertical movement on any change of
# the vertical scroll, whole rows or pixels.
class TilemapRenderer
  Tile = Struct.new(:visible)
  attr_reader :coordinate_updates, :z_updates

  def initialize
    @tile_offset_y = 0
    @pixel_offset_y = 0
    @coordinate_updates = []
    @z_updates = []
  end

  # One frame of the original update(); returns whether tile z is refreshed.
  def frame(tile_offset_y: @tile_offset_y, pixel_offset_y: @pixel_offset_y,
            bridge_changed: false, full_refresh: false)
    @screen_moved_vertically = bridge_changed
    @scroll = [tile_offset_y, pixel_offset_y, full_refresh]
    @returned = check_if_screen_moved
    @screen_moved_vertically
  end
  attr_reader :returned

  def check_if_screen_moved
    tile_offset_y, pixel_offset_y, full_refresh = @scroll
    if tile_offset_y != @tile_offset_y
      @tile_offset_y = tile_offset_y
      @screen_moved_vertically = true
    end
    if pixel_offset_y != @pixel_offset_y
      @pixel_offset_y = pixel_offset_y
      @screen_moved_vertically = true
    end
    full_refresh
  end

  def refresh_tile_coordinates(tile, _x, _y)
    @coordinate_updates << tile
  end

  def refresh_tile_z(tile, _map, _y, _layer, _tile_id)
    @z_updates << tile
  end
end

TestPort.load(["engine/profiles/essentials-v21/10_tilemap_renderer.rb"])
LOG = TestPort.capture { R36S.apply_fixes }

class TilemapRendererFixTest < Minitest::Test
  def setup
    @renderer = TilemapRenderer.new
  end

  def test_applied
    assert_match(/tilemap fix applied/, LOG)
  end

  # The stand-in's methods aren't Essentials v21.1's
  def test_scrolling_fix_skipped_for_another_renderer
    assert_match(/tilemap scrolling fix skipped: update, check_if_screen_moved, refresh_tile_coordinates, /, LOG)
    refute_includes TilemapRenderer.ancestors, R36S::TilemapRendererScroll
  end

  def test_pixel_scrolling_keeps_tile_z
    refute @renderer.frame(pixel_offset_y: 8)
  end

  def test_row_scrolling_refreshes_tile_z
    assert @renderer.frame(tile_offset_y: 1, pixel_offset_y: 0)
  end

  def test_bridge_change_refreshes_tile_z
    assert @renderer.frame(pixel_offset_y: 8, bridge_changed: true)
  end

  def test_full_refresh_refreshes_tile_z_and_is_returned
    assert @renderer.frame(pixel_offset_y: 8, full_refresh: true)
    assert_equal true, @renderer.returned
  end

  def test_still_screen_keeps_tile_z
    refute @renderer.frame
  end

  def test_invisible_tiles_are_skipped
    hidden = TilemapRenderer::Tile.new(false)
    shown = TilemapRenderer::Tile.new(true)
    [hidden, shown].each do |tile|
      @renderer.refresh_tile_coordinates(tile, 0, 0)
      @renderer.refresh_tile_z(tile, nil, 0, 0, 1)
    end
    assert_equal [shown], @renderer.coordinate_updates
    assert_equal [shown], @renderer.z_updates
  end

  def test_skipped_when_the_renderer_differs
    script = <<~RUBY
      module Graphics; def self.update; end; end
      load #{File.join(ROOT, 'engine/runtime/preload.rb').inspect}
      class TilemapRenderer; def update; end; end
      load #{File.join(ROOT, 'engine/profiles/essentials-v21/10_tilemap_renderer.rb').inspect}
    RUBY
    output = IO.popen([RbConfig.ruby, "-e", script], err: %i[child out], &:read)
    assert_match(/tilemap fix skipped/, output)
  end
end
