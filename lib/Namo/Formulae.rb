# Namo/Formulae.rb
# Namo::Formulae

class Namo
  class Formulae
    include Enumerable

    def [](name)
      @store[name]
    end

    def []=(name, callable)
      @store[name] = callable
    end

    def attach(modul)
      raise_unless_formulary(modul)
      modul.public_instance_methods(false).each{|name| bind(name, modul)}
      self
    end
    alias_method :<<, :attach

    def detach(constituent)
      case constituent
      when Symbol
        @store.delete(constituent)
      when Module
        raise_unless_formulary(constituent)
        constituent.public_instance_methods(false).each{|name| @store.delete(name)}
      else
        raise TypeError, "can't detach #{constituent.class} from a Formulae; expected a Symbol or a Module (formulary)"
      end
      self
    end

    def derive(name, row, namo, *arguments)
      formula = self[name]
      required, maximum = parameter_counts(name)
      if required >= 2
        raise_unless_namo_context(name, namo)
        formula.call(row, namo, *arguments)
      elsif maximum == 0
        formula.call
      else
        formula.call(row)
      end
    end

    def required_parameter_count(name)
      parameter_counts(name).first
    end

    def maximum_parameter_count(name)
      parameter_counts(name).last
    end

    def keys
      @store.keys
    end

    def key?(name)
      @store.key?(name)
    end

    def empty?
      @store.empty?
    end

    def each(&block)
      return enum_for(:each) unless block_given?
      @store.each(&block)
    end

    def delete(name)
      @store.delete(name)
    end

    def merge(other)
      self.class.new(@store.merge(other.to_h))
    end

    def reject(&block)
      self.class.new(@store.reject(&block))
    end

    def dup
      self.class.new(@store.dup)
    end

    def to_h
      @store.dup
    end

    def ==(other)
      other.is_a?(Formulae) && keys.sort == other.keys.sort
    end

    def eql?(other)
      self == other
    end

    def hash
      keys.sort.hash
    end

    def inspect
      "#<#{self.class} #{@store.keys.inspect}>"
    end

    private

    def initialize(store = {})
      @store = store
      @parameter_counts = {}.compare_by_identity
    end

    def host
      @host ||= Object.new
    end

    def bind(name, modul)
      raise_unless_formulary(modul)
      host.extend(modul)
      self[name] = modul.instance_method(name).bind(host)
      self
    end

    def raise_unless_formulary(modul)
      unless modul.include?(Namo::Formulary)
        raise ArgumentError, "not a Namo::Formulary: #{modul}"
      end
    end

    def parameter_counts(name)
      formula = self[name]
      @parameter_counts[formula] ||= counted_parameters(parameters_of(formula).map(&:first))
    end

    def counted_parameters(kinds)
      required = kinds.count(:req)
      return [required, nil] if kinds.include?(:rest)
      [required, required + kinds.count(:opt)]
    end

    # A proc's own parameters mark everything optional, and its arity ignores
    # optionals, so it is read as the lambda it would be.
    def parameters_of(formula)
      case formula
      when Proc; formula.parameters(lambda: true)
      when Method; formula.parameters
      else formula.method(:call).parameters
      end
    end

    def raise_unless_namo_context(name, namo)
      unless namo
        raise ArgumentError, "collection-scoped formula #{name.inspect} requires a Namo context, but this Row has none"
      end
    end
  end
end
