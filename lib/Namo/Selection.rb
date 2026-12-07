# Namo/Selection.rb
# Namo::Selection

class Namo
  class Selection
    def dimensions
      @matchers.map(&:first)
    end

    def match?(row)
      @matchers.all?{|dimension, matcher| matcher.call(row[dimension])}
    end

    private

    def initialize(selections)
      @matchers = selections.map{|dimension, coordinate| [dimension, matcher(coordinate)]}
    end

    def matcher(coordinate)
      case coordinate
      when Array; ->(value){coordinate.include?(value)}
      when Range; ->(value){coordinate.cover?(value)}
      when Proc; coordinate
      when Regexp; ->(value){coordinate.match?(value.to_s)}
      else ->(value){value == coordinate}
      end
    end
  end
end
