# Pokémon Essentials checks the arguments of its data lookups (GameData's
# get and try_get, a map's terrain tags, ...) with Kernel#validate, which
# built the list of error messages, empty when the arguments were right, on
# each of the hundreds of calls a map frame makes. Now the checks run first,
# the same ones, and the game's own validate runs, to build the messages and
# raise, only when one fails.
module R36S
  module FastValidate
    # Essentials v21.1's Kernel#validate, as instructions_crc sees it without
    # its strings (games translate the messages)
    STOCK = 0x040d9dfa

    private

    def validate(value_pairs)
      return super unless value_pairs.is_a?(Hash)
      value_pairs.each_pair do |value, condition|
        ok = if condition.is_a?(Array)
               condition.any? { |klass| value.is_a?(klass) }
             elsif condition.is_a?(Symbol)
               value.respond_to?(condition)
             else
               value.is_a?(condition)
             end
        return super unless ok
      end
      nil
    end
  end
end

if Kernel.private_method_defined?(:validate) &&
   R36S.instructions_crc(Kernel, :validate, strings: false) == R36S::FastValidate::STOCK
  Kernel.prepend(R36S::FastValidate)
  R36S.log("validate fix applied")
else
  R36S.log("validate fix skipped: Kernel#validate differs from Essentials v21.1")
end
