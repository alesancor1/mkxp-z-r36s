# Añil's Pokémon Centres have a counter for online play: the Cable Club
# assistant (common event 12) and the Mystery Gift delivery man (18 to 20).
# Both need the internet, which the R36S lacks. As in the copy of the game
# this port was first played with, each of the 16 centres loads without them,
# their counter replaced by furniture. A centre that isn't laid out as
# expected is left as it is.
module R36S
  module OnlineCounter
    CENTRES = [31, 36, 43, 48, 51, 52, 70, 77, 123, 124, 126, 129, 159, 187, 188, 193].freeze
    # Event name => the common events its pages call.
    NPCS = { "Asistente Centro Pokemon" => [12], "Repartidor" => [18, 19, 20] }.freeze
    # [x, y, layer, tile before, tile after]
    TILES = [
      [3, 5, 1, 1099, 0], [4, 5, 1, 1100, 0], [5, 5, 1, 1101, 0],
      [3, 6, 1, 1107, 0], [4, 6, 1, 1108, 0], [5, 6, 1, 1109, 0],
      [3, 6, 2, 391, 925], [4, 6, 2, 0, 926], [5, 6, 2, 0, 925], [6, 6, 2, 0, 926],
      [3, 7, 2, 399, 933], [4, 7, 2, 0, 934], [5, 7, 2, 0, 933], [6, 7, 2, 0, 934],
      [3, 8, 2, 0, 941], [4, 8, 2, 0, 942], [5, 8, 2, 0, 941], [6, 8, 2, 0, 942]
    ].freeze

    def self.change(map)
      npcs = map.events.select { |_id, event| NPCS[event.name] == calls(event) }
      return false unless npcs.size == NPCS.size &&
                          TILES.all? { |x, y, z, before, _| map.data[x, y, z] == before }
      npcs.each_key { |id| map.events.delete(id) }
      TILES.each { |x, y, z, _, after| map.data[x, y, z] = after }
      true
    end

    def self.calls(event)
      event.pages.flat_map { |page| page.list.select { |c| c.code == 117 }.map { |c| c.parameters[0] } }.uniq.sort
    end

    def self.loaded(path, data)
      id = path.to_s[/(?:\A|[\/\\])Map(\d{3})\.rxdata\z/i, 1].to_i
      return unless CENTRES.include?(id) && data.respond_to?(:events)
      changed = change(data)
      @logged ||= {}
      return if @logged[id]
      @logged[id] = true
      R36S.log(changed ? "map #{id}: online counter removed" : "map #{id}: not as expected, online counter kept")
    end

    module LoadData
      private

      def load_data(path, *rest)
        data = super
        OnlineCounter.loaded(path, data)
        data
      end
    end
  end
end

if Kernel.private_method_defined?(:load_data)
  Kernel.prepend(R36S::OnlineCounter::LoadData)
  R36S.log("online counter fix applied")
else
  R36S.log("online counter fix skipped: no load_data")
end
