# Namo/Row.rb
# Namo::Row

class Namo
  class Row
    def [](name, *arguments)
      raise_unless_expected_arguments(name, arguments)
      if @formulae.key?(name)
        @formulae.derive(name, self, @namo, *arguments)
      else
        @row[name]
      end
    end

    def ==(other)
      other.is_a?(Row) && @row == other.to_h
    end

    def eql?(other)
      other.is_a?(Row) && @row.eql?(other.to_h)
    end

    def hash
      @row.hash
    end

    def match?(selections)
      selections.all? do |dimension, coordinate|
        case coordinate
        when Array
          coordinate.include?(self[dimension])
        when Range
          coordinate.cover?(self[dimension])
        when Proc
          coordinate.call(self[dimension])
        when Regexp
          coordinate.match?(self[dimension].to_s)
        else
          self[dimension] == coordinate
        end
      end
    end

    def to_h
      @row
    end

    def inspect
      "#<#{self.class} #{inspected_row}#{inspected_derived}>"
    end

    private

    def inspected_row
      @row.merge(inspected_derivations).inspect
    end

    # As Namo#inspected_derivations: the value where there is one to show, and
    # the derived list to name it either way.
    def inspected_derivations
      @formulae.keys.each_with_object({}) do |dimension, derived|
        next if @formulae.required_parameter_count(dimension) > 2
        derived[dimension] = self[dimension]
      rescue StandardError
        next
      end
    end

    def inspected_derived
      @formulae.keys.empty? ? '' : " derived: #{@formulae.keys.inspect}"
    end

    def initialize(row, formulae, namo = nil)
      @row = row
      @formulae = formulae
      @namo = namo
    end

    def expected_argument_counts(name)
      return [0, 0] unless @formulae.key?(name)
      required = @formulae.required_parameter_count(name)
      return [0, 0] unless required >= 2
      maximum = @formulae.maximum_parameter_count(name)
      [required - 2, maximum && maximum - 2]
    end

    def raise_unless_expected_arguments(name, arguments)
      minimum, maximum = expected_argument_counts(name)
      return if arguments.length >= minimum && (maximum.nil? || arguments.length <= maximum)
      raise ArgumentError, "wrong number of arguments for #{name.inspect} (given #{arguments.length}, expected #{expected_arguments(minimum, maximum)})"
    end

    def expected_arguments(minimum, maximum)
      if maximum.nil?
        "#{minimum}+"
      elsif maximum > minimum
        "#{minimum}..#{maximum}"
      else
        minimum.to_s
      end
    end
  end
end
