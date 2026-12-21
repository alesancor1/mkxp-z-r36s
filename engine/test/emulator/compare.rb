# engine/test/emulator/compare.rb <run> <run>: what differs between two runs
# of the emulator (README.md here), such as compare.sh's without and with a
# fix: whether each finished, the fix lines of their logs, every sprite shown
# and every event on each frame (state.txt, events.txt), the screens
# (snapN.raw), and the objects the game made a frame (allocs.txt). A run is
# a folder of .work/emulator/runs/. Exits 1 if the game differs: a run that
# didn't finish, a frame or a screen.
module R36SCompare
  SHOWN = 3     # lines, events or variables shown of the first frame that differs
  WIDTH = 150   # characters shown of a line

  module_function

  # Each frame of a state.txt or events.txt in turn: its lines, the header
  # ("frame N ...") first. Runs' dumps take tens of megabytes: one frame at
  # a time.
  def each_frame(path)
    return enum_for(:each_frame, path) unless block_given?
    frame = nil
    File.foreach(path, chomp: true) do |line|
      if line.start_with?("frame ")
        yield frame if frame
        frame = [line]
      elsif frame
        frame << line
      end
    end
    yield frame if frame
  end

  def take(frames)
    frames.next
  rescue StopIteration
    nil
  end

  def cut(text)
    text.size > WIDTH ? "#{text[0, WIDTH - 3]}..." : text
  end

  # The lines of one frame not in the other, as many times as they're there
  # more
  def only(lines, other)
    left = other.tally
    lines.reject { |line| left[line].to_i.positive? && (left[line] -= 1) }
  end

  # events.txt's lines of a frame: { "player" => { "@x" => "12", ... } }, a
  # second follower "follower 2"
  def characters(frame)
    seen = Hash.new(0)
    frame.drop(1).to_h do |line|
      name, vars = line.split(" ", 2)
      seen[name] += 1
      name = "#{name} #{seen[name]}" if seen[name] > 1
      [name, (vars || "").split(/ (?=@\w+=)/).to_h { |pair| pair.split("=", 2) }]
    end
  end

  # For events.txt's first frame that differs: what changed, by character
  def changes(a, b, names)
    out = []
    out << "    #{cut("#{a[0]}  /  #{b[0]}")}" if a[0] != b[0]
    ca = characters(a)
    cb = characters(b)
    (ca.keys | cb.keys).each do |who|
      next if ca[who] == cb[who]
      unless ca[who] && cb[who]
        out << "    #{who} only in #{ca[who] ? names[0] : names[1]}"
        next
      end
      vars = (ca[who].keys | cb[who].keys).reject { |var| ca[who][var] == cb[who][var] }
      shown = vars.first(SHOWN).map { |var| "#{var} #{ca[who][var] || '-'} / #{cb[who][var] || '-'}" }
      shown << "#{vars.size - SHOWN} more" if vars.size > SHOWN
      out << "    #{cut("#{who}: #{shown.join(', ')}")}"
    end
    out.first(SHOWN + 1)
  end

  # How a dump's frames differ: [report lines, whether they do]
  def frames(file, dirs, names)
    paths = dirs.map { |dir| File.join(dir, file) }
    missing = paths.reject { |path| File.exist?(path) }.map { |path| File.basename(File.dirname(path)) }
    return [["#{file.ljust(11)} not in #{missing.join(' and ')}"], false] unless missing.empty?
    a_frames, b_frames = paths.map { |path| each_frame(path) }
    total = differ = only_a = only_b = 0
    first = nil
    first_lines = []
    loop do
      a = take(a_frames)
      b = take(b_frames)
      break unless a || b
      total += 1
      next if a == b
      differ += 1
      a_only = only(a || [], b || [])
      b_only = only(b || [], a || [])
      only_a += a_only.size
      only_b += b_only.size
      next if first
      first = (a || b)[0][/\Aframe (\d+)/, 1]
      first_lines =
        if file == "events.txt" && a && b
          changes(a, b, names)
        else
          a_only.first(SHOWN).map { |line| "    #{names[0]}: #{cut(line)}" } +
            b_only.first(SHOWN).map { |line| "    #{names[1]}: #{cut(line)}" }
        end
    end
    return [["#{file.ljust(11)} the same on all #{total} frames"], false] if differ.zero?
    [["#{file.ljust(11)} differs on #{differ} of #{total} frames, first on frame #{first}: " \
      "#{only_a} lines only in #{names[0]}, #{only_b} only in #{names[1]}"] + first_lines, true]
  end

  # How the screens differ: [report lines, whether they do]
  def snaps(dirs)
    shots = dirs.flat_map { |dir| Dir[File.join(dir, "snap*.raw")].map { |path| File.basename(path, ".raw") } }
    lines = shots.uniq.sort_by { |name| name[/\d+/].to_i }.map do |name|
      a, b = dirs.map { |dir| File.join(dir, "#{name}.raw") }
      next "#{name.ljust(11)} not in both runs" unless File.exist?(a) && File.exist?(b)
      a = File.binread(a)
      b = File.binread(b)
      next "#{name.ljust(11)} differs in size" if a.bytesize != b.bytesize
      pixels = a.unpack("L*").zip(b.unpack("L*")).count { |pa, pb| pa != pb }
      pixels.zero? ? "#{name.ljust(11)} the same" : "#{name.ljust(11)} differs in #{pixels} of #{a.bytesize / 4} pixels"
    end
    [lines, lines.any? { |line| !line.end_with?("the same") }]
  end

  # allocs.txt: { phase => "mean, median" }
  def allocs(dir)
    path = File.join(dir, "allocs.txt")
    return {} unless File.exist?(path)
    File.readlines(path, chomp: true).to_h do |line|
      [line.split.first, "#{line[/mean\s+([\d.]+)/, 1]}, #{line[/median\s+(\d+)/, 1]}"]
    end
  end

  def objects(dirs, names)
    counts = dirs.map { |dir| allocs(dir) }
    phases = counts.flat_map(&:keys).uniq
    return [] if phases.empty?
    width = [names[0].size, 16].max + 2
    ["objects the game made a frame, mean, median (allocs.txt):",
     "    #{''.ljust(6)}#{names[0].ljust(width)}#{names[1]}"] +
      phases.map { |phase| "    #{phase.ljust(6)}#{(counts[0][phase] || '-').ljust(width)}#{counts[1][phase] || '-'}" }
  end

  def log(dir)
    path = File.join(dir, "mkxp-z.log")
    File.exist?(path) ? File.readlines(path, chomp: true) : []
  end

  # "done after N frames", or why not
  def finished(lines)
    done = lines.reverse.find { |line| line.include?("[bed] done after ") }
    return [done[/done after \d+ frames/], true] if done
    error = lines.find { |line| line.match?(/\[bed\] [A-Z][\w:]*: /) } || lines.find { |l| l.start_with?("engine exit") }
    ["didn't finish: #{cut(error || lines.last || 'no log')}", false]
  end

  # The report on two runs, and whether the game differs between them
  def report(dirs)
    names = dirs.map { |dir| File.basename(dir) }
    logs = dirs.map { |dir| log(dir) }
    out = []
    differs = false
    dirs.each_with_index do |dir, i|
      status, done = finished(logs[i])
      differs ||= !done
      out << "#{dir}: #{status}"
    end
    fixes = logs.map { |lines| lines.grep(/\[r36s\]/) }
    out.concat((fixes[0] - fixes[1]).map { |line| "log         only in #{names[0]}: #{line}" })
    out.concat((fixes[1] - fixes[0]).map { |line| "log         only in #{names[1]}: #{line}" })
    %w[state.txt events.txt].each do |file|
      lines, differ = frames(file, dirs, names)
      out.concat(lines)
      differs ||= differ
    end
    lines, differ = snaps(dirs)
    out.concat(lines)
    differs ||= differ
    out.concat(objects(dirs, names))
    [out, differs]
  end

  def main(args)
    unless args.size == 2 && args.all? { |dir| File.directory?(dir) }
      warn("usage: ruby engine/test/emulator/compare.rb <run folder> <run folder>")
      return 2
    end
    lines, differs = report(args)
    puts(lines)
    differs ? 1 : 0
  end
end

exit(R36SCompare.main(ARGV)) if $PROGRAM_NAME == __FILE__
