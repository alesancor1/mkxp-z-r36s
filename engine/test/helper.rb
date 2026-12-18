# Shared by the engine's and the ports' tests. Each test file runs in its own
# Ruby process (engine/build/test.sh): fixes patch classes for good, so files can't
# share one.
require "minitest/autorun"
require "fileutils"
require "stringio"
require "tmpdir"

ROOT = File.expand_path("../..", __dir__)

# mkxp-z's Graphics module, reduced to what the scripts use.
module Graphics
  @frame_count = 0
  class << self
    attr_accessor :frame_count

    def update
      @frame_count += 1
    end
  end
end

module TestPort
  # Lays out a port folder as on the console (r36s/ with the loader, fixes/
  # and patches/, logs/) in a temporary directory, then loads preload.rb from
  # it. fixes: repository paths, or { "file.rb" => "source" }; patches:
  # { "file.patch" => "text" }.
  def self.load(fixes = [], patches = {})
    dir = Dir.mktmpdir("r36s-test-")
    Minitest.after_run { FileUtils.rm_rf(dir) }
    r36s = File.join(dir, "r36s")
    FileUtils.mkdir_p(File.join(r36s, "fixes"))
    FileUtils.cp(Dir[File.join(ROOT, "engine/runtime/*.rb")], r36s)
    fixes.each do |name, source|
      target = File.join(r36s, "fixes", File.basename(name))
      source ? File.write(target, source) : FileUtils.cp(File.join(ROOT, name), target)
    end
    FileUtils.mkdir_p(File.join(r36s, "patches")) unless patches.empty?
    patches.each { |name, text| File.binwrite(File.join(r36s, "patches", name), text) }
    Kernel.load(File.join(r36s, "preload.rb"))
    dir
  end

  # What the block logs (R36S.log writes to $stdout).
  def self.capture
    saved = $stdout
    $stdout = StringIO.new
    yield
    $stdout.string
  ensure
    $stdout = saved
  end
end
