require "minitest/autorun"
require "tmpdir"
require_relative "compare"

# Two runs' folders, as the emulator leaves them, compared
class EmulatorCompareTest < Minitest::Test
  LOG = ["[r36s] tilemap fix applied", "[bed] map 3 Ruta 1 45x85, 25 events, row y 14, 24..36",
         "[bed] done after 3 frames", "wall 12 s"].freeze
  STATE = { 0 => ["frame 0 player 29,14", "[\"Sprite\", 1]", "[\"Sprite\", 1]"],
            1 => ["frame 1 player 29,14", "[\"Sprite\", 2]"],
            2 => ["frame 2 player 30,14", "[\"Sprite\", 3]"] }.freeze
  EVENTS = { 0 => ["frame 0 map 3 display 0,0", "player @move_speed=3.5 @x=29", "ev1 @x=4", "follower @x=28"],
             1 => ["frame 1 map 3 display 0,0", "player @move_speed=5.5 @x=29", "ev1 @x=4", "follower @x=28"],
             2 => ["frame 2 map 3 display 8,0", "player @move_speed=5.5 @x=30", "ev1 @x=4", "follower @x=29"] }.freeze
  ALLOCS = ["idle    20 frames  objects a frame: mean   545.0  median    540  max     700",
            "run    150 frames  objects a frame: mean   886.2  median    870  max    1200"].freeze

  def setup
    @dir = Dir.mktmpdir("compare-test-")
    @runs = %w[a b].map { |name| File.join(@dir, name) }
    @runs.each { |run| write(run) }
  end

  def teardown
    FileUtils.rm_rf(@dir)
  end

  def write(run, log: LOG, state: STATE, events: EVENTS, snaps: { 1 => [1, 2, 3, 4] })
    FileUtils.mkdir_p(run)
    File.write(File.join(run, "mkxp-z.log"), "#{log.join("\n")}\n")
    File.write(File.join(run, "state.txt"), "#{state.values.flatten.join("\n")}\n")
    File.write(File.join(run, "events.txt"), "#{events.values.flatten.join("\n")}\n")
    snaps.each { |n, pixels| File.binwrite(File.join(run, "snap#{n}.raw"), pixels.pack("L*")) }
    File.write(File.join(run, "allocs.txt"), "#{ALLOCS.join("\n")}\n")
  end

  def report
    R36SCompare.report(@runs)
  end

  def test_the_same_runs_are_the_same
    lines, differs = report
    refute differs
    assert_includes lines, "#{@runs[0]}: done after 3 frames"
    assert_includes lines, "state.txt   the same on all 3 frames"
    assert_includes lines, "events.txt  the same on all 3 frames"
    assert_includes lines, "snap1       the same"
    assert_empty lines.grep(/^log/)
  end

  def test_what_differs_and_where_first
    events = EVENTS.merge(1 => EVENTS[1].map { |line| line.sub("5.5", "5.01") },
                          2 => EVENTS[2].map { |line| line.sub("5.5", "5.01").sub("display 8,0", "display 6,0") })
    write(@runs[1], log: LOG.dup.insert(1, "[r36s] run speed fix applied"),
                    state: STATE.merge(2 => ["frame 2 player 30,14", "[\"Sprite\", 4]"]),
                    events: events, snaps: { 1 => [1, 2, 3, 5] })
    lines, differs = report
    assert differs
    assert_includes lines, "log         only in b: [r36s] run speed fix applied"
    assert_includes lines, "state.txt   differs on 1 of 3 frames, first on frame 2: 1 lines only in a, 1 only in b"
    assert_includes lines, "    a: [\"Sprite\", 3]"
    assert_includes lines, "    b: [\"Sprite\", 4]"
    assert_includes lines, "events.txt  differs on 2 of 3 frames, first on frame 1: 3 lines only in a, 3 only in b"
    assert_includes lines, "    player: @move_speed 5.5 / 5.01"
    assert_includes lines, "snap1       differs in 1 of 4 pixels"
  end

  def test_a_line_there_twice_in_one_run_and_once_in_the_other
    write(@runs[1], state: STATE.merge(0 => STATE[0].first(2)))
    lines, = report
    assert_includes lines, "state.txt   differs on 1 of 3 frames, first on frame 0: 1 lines only in a, 0 only in b"
  end

  def test_a_run_that_did_not_finish
    write(@runs[1], log: ["[bed] NoMethodError: undefined method `x' for nil", "engine exit 1", "wall 3 s"],
                    state: STATE.slice(0), events: EVENTS.slice(0))
    lines, differs = report
    assert differs
    assert_includes lines, "#{@runs[1]}: didn't finish: [bed] NoMethodError: undefined method `x' for nil"
    assert_includes lines, "state.txt   differs on 2 of 3 frames, first on frame 1: 4 lines only in a, 0 only in b"
  end

  def test_the_objects_a_frame_side_by_side
    lines, = report
    assert_includes lines, "objects the game made a frame, mean, median (allocs.txt):"
    assert_includes lines, "    run   886.2, 870        886.2, 870"
  end

  def test_usage
    assert_output(nil, /usage/) { assert_equal 2, R36SCompare.main([@runs[0]]) }
  end
end
