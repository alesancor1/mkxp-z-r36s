require "minitest/autorun"
require "fileutils"
require "json"
require "open3"
require "tmpdir"

# .github/release.sh, run in a throwaway copy of the repository, against a
# fake GitHub.
class ReleaseTest < Minitest::Test
  ROOT = File.expand_path("../..", __dir__)
  COPIED = %w[Makefile engine ports/build .github LICENSE NOTICE.md README.md .gitignore].freeze
  PROFILE = Dir.children(File.join(ROOT, "engine/profiles")).first

  # gh, as release.sh uses it, with GitHub in the folder $FAKE_GH: calls (one
  # line each), releases/<tag> (JSON) and tags/<tag>.
  FAKE_GH = <<~'RUBY'.freeze
    #!/usr/bin/env ruby
    require "fileutils"
    require "json"
    hub = ENV.fetch("FAKE_GH")
    File.write(File.join(hub, "calls"), "#{ARGV.join(' ')}\n", mode: "a")
    path = ->(*parts) { File.join(hub, *parts) }
    option = ->(name) { ARGV[ARGV.index(name) + 1] }
    case ARGV
    in ["release", "view", tag, *] then exit(File.exist?(path["releases", tag]) ? 0 : 1)
    in ["release", "delete", tag, *] then FileUtils.rm_f([path["releases", tag], path["tags", tag]])
    in ["release", "create", tag, *rest]
      File.write(path["tags", tag], option["--target"])
      File.write(path["releases", tag], JSON.generate(
        "assets" => rest.take_while { |arg| !arg.start_with?("--") }.map { |file| File.basename(file) },
        "target" => option["--target"], "title" => option["--title"],
        "notes" => File.read(option["--notes-file"])
      ))
    in ["api", "-X", "DELETE", ref] then FileUtils.rm_f(path["tags", File.basename(ref)])
    in ["api", ref, *] then exit(File.exist?(path["tags", File.basename(ref)]) ? 0 : 1)
    end
  RUBY

  def setup
    @repo = Dir.mktmpdir("r36s-release-")
    @hub = Dir.mktmpdir("r36s-github-")
    COPIED.each do |path|
      FileUtils.mkdir_p(File.dirname(File.join(@repo, path)))
      FileUtils.cp_r(File.join(ROOT, path), File.join(@repo, path))
    end
    %w[bin releases tags].each { |dir| FileUtils.mkdir_p(File.join(@hub, dir)) }
    File.write(File.join(@hub, "bin/gh"), FAKE_GH)
    File.chmod(0o755, File.join(@hub, "bin/gh"))
    git("init", "-q")
    add_port("demo", PROFILE)
  end

  def teardown
    FileUtils.rm_rf([@repo, @hub])
  end

  def git(*args)
    output, status = Open3.capture2e("git", "-C", @repo, "-c", "user.name=test",
                                     "-c", "user.email=test@example.invalid", *args)
    assert status.success?, output
    output
  end

  def head
    git("rev-parse", "HEAD").chomp
  end

  def write(path, text = "x\n")
    file = File.join(@repo, path)
    FileUtils.mkdir_p(File.dirname(file))
    File.write(file, text)
  end

  def change(path, message = "change #{path}")
    file = File.join(@repo, path)
    FileUtils.mkdir_p(File.dirname(file))
    File.write(file, "# changed\n", mode: "a")
    git("add", "-A")
    git("commit", "-q", "-m", message)
  end

  def add_port(name, profiles)
    write("ports/#{name}/port.env", <<~ENV)
      PORT_TITLE="#{name.capitalize}"
      GAME_VERSION=2.0
      LAUNCHER="#{name.capitalize}.sh"
      PORT_DIR=#{name}
      PROFILES="#{profiles}"
    ENV
    write("ports/#{name}/launcher.sh", "source \"$(dirname \"$(readlink -f \"$0\")\")/#{name}/engine/launch.sh\"\n")
    write("ports/#{name}/fixes/50_fix.rb", "# fix\n")
    change("ports/#{name}/fixes/50_fix.rb", "add #{name}")
  end

  def release_sh(*args)
    env = { "PATH" => "#{@hub}/bin:#{ENV.fetch('PATH')}", "FAKE_GH" => @hub, "GITHUB_REPOSITORY" => "test/test" }
    Open3.capture2e(env, File.join(@repo, ".github/release.sh"), *args, chdir: @repo)
  end

  def run!(*args)
    output, status = release_sh(*args)
    assert status.success?, output
    output
  end

  def refused(*args)
    output, status = release_sh(*args)
    refute status.success?, output
    output
  end

  # Tags the current commit as each package's first release.
  def released(*packages)
    packages.each { |package| git("tag", "#{package}-1") }
  end

  def changelog(package)
    run!("changelog", package, "2")
  end

  # What the Release workflow's build job hands over, in dist/.
  def built(package)
    write("dist/#{package}.zip", "#{package} zip")
    write("dist/sources.tar.gz", "sources")
  end

  def on_github(kind, name, content = "")
    File.write(File.join(@hub, kind, name), content)
  end

  def github_release(tag)
    JSON.parse(File.read(File.join(@hub, "releases", tag)))
  end

  def gh_calls
    File.exist?(File.join(@hub, "calls")) ? File.read(File.join(@hub, "calls")) : ""
  end

  def test_package_names_are_checked
    add_port("Bad-Id", "")
    assert_match(/lowercase letters/, refused("check", "Bad-Id", "1"))
    add_port("tools", "")
    assert_match(/the name 'tools' is taken/, refused("check", "tools", "1"))
    assert_match(/nope is not a package/, refused("check", "nope", "1"))
    assert_empty gh_calls
  end

  def test_versions_are_checked
    ["", "-1", ".1", "1..2", "1/2", "1 2", "1.", "1.lock"].each do |version|
      assert_match(/a version is letters, digits and \. _ \+ -, e\.g\. 1\.0\.0/, refused("check", "demo", version), version)
    end
    assert_empty gh_calls
  end

  def test_the_tag_adds_the_package
    assert_match(/demo-1\.0: give the version alone \(1\.0\), the tag adds demo-/, refused("check", "demo", "demo-1.0"))
    assert_match(/engine-v2_rc\+1: ready to build/, run!("check", "engine", "v2_rc+1"))
  end

  def test_check_before_building
    assert_match(/demo-1: ready to build/, run!("check", "demo", "1"))
    on_github("releases", "demo-1")
    on_github("tags", "demo-1")
    assert_match(/demo-1 exists \(release tag\): tick overwrite to replace it/, refused("check", "demo", "1"))
    assert_match(/demo-1: replaces the release tag, ready to build/, run!("check", "demo", "1", "--overwrite"))
    refute_match(/^(release delete|release create|api -X)/, gh_calls)
  end

  def test_first_release
    assert_equal "First release.\n", changelog("demo")
  end

  def test_changelog_lists_the_commits_since_the_previous_release
    released("demo")
    change("ports/demo/fixes/50_fix.rb", "fix(demo): one")
    change("ports/demo/fixes/50_fix.rb", "fix(demo): two")
    assert_match(/\ASince demo-1:\n\n- fix\(demo\): two \(\h+\)\n- fix\(demo\): one \(\h+\)\n\z/, changelog("demo"))
  end

  def test_changelog_of_a_rebuild
    released("demo")
    assert_equal "Since demo-1:\n\n- Rebuilt without changes.\n", changelog("demo")
  end

  def test_a_replaced_release_is_not_its_own_previous_release
    released("demo")
    change("ports/demo/fixes/50_fix.rb", "fix(demo): one")
    git("tag", "demo-2")
    change("ports/demo/fixes/50_fix.rb", "fix(demo): two")
    log = changelog("demo")
    assert_match(/\ASince demo-1:/, log)
    assert_includes log, "fix(demo): one"
  end

  # The changelogs that list a commit to each file.
  def test_whose_changes_each_file_is
    add_port("other", "")
    released("engine", "demo", "other")
    everyone = %w[engine demo other]
    expected = {
      "ports/demo/fixes/50_fix.rb" => %w[demo],
      "ports/demo/launcher.sh" => %w[demo],
      "ports/demo/controls.txt" => %w[demo],
      "engine/standalone/README.md" => %w[engine],
      "engine/standalone/launcher.sh" => %w[engine],
      "engine/standalone/controls.txt" => %w[engine],
      "engine/profiles/#{PROFILE}/new_fix.rb" => %w[engine demo],
      "engine/patches/mkxp-z/0005-scene-local-reinsert.patch" => everyone,
      "engine/runtime/launch.sh" => everyone,
      "engine/build/engine.sh" => everyone,
      "engine/build/Dockerfile" => everyone,
      "ports/build/package.sh" => everyone,
      "Makefile" => everyone,
      "README.md" => [], "CONTRIBUTING.md" => [], "AGENTS.md" => [],
      "engine/test/new_test.rb" => [], "ports/demo/test/fix_test.rb" => [],
      "ports/build/test/new_test.rb" => [], ".github/test/new_test.rb" => [],
      ".github/workflows/test.yml" => [], ".github/workflows/release.yml" => [], ".github/release.sh" => [],
      "engine/build/test.sh" => [],
      "ports/build/game-scripts.rb" => [], "ports/build/tools.sh" => []
    }
    expected.each_key { |path| change(path) }
    logs = everyone.to_h { |package| [package, changelog(package).lines] }
    expected.each do |path, packages|
      listing = everyone.select { |package| logs[package].any? { |line| line.start_with?("- change #{path} (") } }
      assert_equal packages, listing, path
    end
  end

  def test_publish_releases_the_build_at_the_current_commit
    released("demo")
    change("ports/demo/fixes/50_fix.rb", "fix(demo): typing")
    built("demo")
    run!("publish", "demo", "1.1")
    release = github_release("demo-1.1")
    assert_equal head, release["target"]
    assert_equal "Demo 2.0 (v1.1)", release["title"]
    assert_equal %w[demo-1.1-sources.tar.gz demo-1.1.zip], release["assets"].sort
    assert_match(/^## Changes\n\nSince demo-1:\n\n- fix\(demo\): typing \(\h+\)\n\z/, release["notes"])
    assert_includes release["notes"], "into `ports/demo/game/`"
    assert_includes release["notes"], "start **Demo** from Ports"
    assert_equal "demo zip", File.read(File.join(@repo, ".work/release/assets/demo-1.1.zip"))
    assert_equal "sources", File.read(File.join(@repo, ".work/release/assets/demo-1.1-sources.tar.gz"))
  end

  def test_publish_the_engine
    built("engine")
    run!("publish", "engine", "1.0.0")
    release = github_release("engine-1.0.0")
    assert_equal "mkxp-z (v1.0.0)", release["title"]
    assert_equal %w[engine-1.0.0-sources.tar.gz engine-1.0.0.zip], release["assets"].sort
    assert_match(/\n## Changes\n\nFirst release\.\n\z/, release["notes"])
  end

  def test_a_version_given_with_its_v_is_titled_once
    built("engine")
    run!("publish", "engine", "v1.0.0")
    assert_equal "mkxp-z (v1.0.0)", github_release("engine-v1.0.0")["title"]
  end

  def test_publish_refuses_what_exists
    built("demo")
    on_github("releases", "demo-1")
    on_github("tags", "demo-1")
    on_github("tags", "demo-2")
    assert_match(/demo-1 exists \(release tag\): tick overwrite to replace it/, refused("publish", "demo", "1"))
    assert_match(/demo-2 exists \(tag\): tick overwrite/, refused("publish", "demo", "2"))
    refute_match(/^(release delete|release create|api -X)/, gh_calls)
  end

  def test_overwrite_replaces_a_release_and_its_tag
    built("demo")
    on_github("releases", "demo-1", "{}")
    on_github("tags", "demo-1", "an older commit")
    run!("publish", "demo", "1", "--overwrite")
    assert_match(/^release delete demo-1 --yes --cleanup-tag$/, gh_calls)
    assert_equal head, github_release("demo-1")["target"]
  end

  def test_overwrite_replaces_a_tag_alone
    built("demo")
    on_github("tags", "demo-1", "an older commit")
    run!("publish", "demo", "1", "--overwrite")
    assert_match(%r{^api -X DELETE repos/\{owner\}/\{repo\}/git/refs/tags/demo-1$}, gh_calls)
    assert_equal head, github_release("demo-1")["target"]
  end

  def test_overwrite_keeps_the_release_without_a_build
    built("engine")
    on_github("releases", "demo-1", "{}")
    on_github("tags", "demo-1")
    assert_match(%r{no dist/demo.zip}, refused("publish", "demo", "1", "--overwrite"))
    assert_equal "{}", File.read(File.join(@hub, "releases", "demo-1"))
    refute_match(/^(release delete|api -X)/, gh_calls)
  end

  def test_sources_leave_out_games
    write("ports/demo/game/Game.ini")   # your copy of the game
    write(".work/engine/src/sdl2/SDL.c")
    write(".work/engine/src/_archives/sdl2.tar.gz")
    assert_empty git("status", "--porcelain")
    run!("sources", "out/sources.tar.gz")
    files = Open3.capture2("tar", "-tzf", File.join(@repo, "out/sources.tar.gz")).first.split("\n")
    assert_includes files, "Makefile"
    assert_includes files, "ports/demo/port.env"
    assert_includes files, ".work/engine/src/sdl2/SDL.c"
    assert_empty files.grep(%r{\Aports/demo/game|_archives})
  end
end
