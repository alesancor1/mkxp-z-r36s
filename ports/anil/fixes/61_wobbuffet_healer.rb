# In Cerulean Cave (map 170), a Nurse Joy heals your Pokémon until Prof. Oak
# hands over the climbing gear (switch 229); then she's gone. As in the copy
# of the game this port was first played with, a Wobbuffet stands in her
# place instead, heals the same way and stays. Left as it is if she isn't
# there as expected.
module R36S
  module WobbuffetHealer
    MAP = 170
    NURSE = 26
    GREETING = "¡Este Wobbuffet ha aprendido Enfermería Pokémon!"

    def self.change(map)
      nurse = map.events[NURSE]
      return false unless nurse && nurse.pages.size == 2
      page = nurse.pages[0]
      list = page.list
      heal = list.index { |c| c.code == 314 }   # Recover All
      return false unless page.graphic.character_name == "enfermera" && list[0].code == 101 &&
                          heal && list[heal + 1]&.code == 101   # her goodbye
      list.delete_at(heal + 1)
      greeting = list[0].parameters[0]
      list[0].parameters[0] = GREETING.dup.force_encoding(greeting.encoding)
      page.graphic.character_name = "202"   # Graphics/Characters/202.png
      page.step_anime = true
      nurse.pages = [page]   # drops the page for once she has gone
      true
    end

    def self.loaded(path, data)
      return unless path.to_s =~ /(?:\A|[\/\\])Map#{MAP}\.rxdata\z/i && data.respond_to?(:events)
      changed = change(data)
      return if @logged
      @logged = true
      R36S.log(changed ? "map #{MAP}: Wobbuffet heals" : "map #{MAP}: not as expected, Nurse Joy kept")
    end

    module LoadData
      private

      def load_data(path, *rest)
        data = super
        WobbuffetHealer.loaded(path, data)
        data
      end
    end
  end
end

if Kernel.private_method_defined?(:load_data)
  Kernel.prepend(R36S::WobbuffetHealer::LoadData)
  R36S.log("Wobbuffet healer fix applied")
else
  R36S.log("Wobbuffet healer fix skipped: no load_data")
end
