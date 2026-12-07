require 'minitest/autorun'
require 'minitest-spec-context'

require 'date'

require_relative '../lib/namo'

module SupportedFlow
  include Namo::Formulary
  def net_volume(row); gross(row) - row[:sells] * 2; end
  private
  def gross(row); row[:buys] + row[:sells]; end
end

describe Namo do
  let(:sample_data) do
    [
      {product: 'Widget', quarter: 'Q1', price: 10.0, quantity: 100},
      {product: 'Widget', quarter: 'Q2', price: 10.0, quantity: 150},
      {product: 'Gadget', quarter: 'Q1', price: 25.0, quantity: 40},
      {product: 'Gadget', quarter: 'Q2', price: 25.0, quantity: 60}
    ]
  end

  let(:sales) do
    Namo.new(sample_data)
  end

  describe "empty Namo" do
    it "has empty dimensions" do
      _(Namo.new.dimensions).must_equal []
    end

    it "has empty data_dimensions" do
      _(Namo.new.data_dimensions).must_equal []
    end

    it "exposes formulae even with no data" do
      namo = Namo.new
      namo[:x] = proc{|r| 42}
      _(namo.dimensions).must_equal [:x]
    end
  end

  describe "construction" do
    it "accepts positional data" do
      _(Namo.new([{x: 1}]).data).must_equal [{x: 1}]
    end

    it "accepts positional data with keyword formulae" do
      namo = Namo.new([{x: 1}], formulae: {y: proc{|r| r[:x] * 2}})
      _(namo.data).must_equal [{x: 1}]
      _(namo.values(:y)).must_equal [2]
    end

    it "produces an empty Namo with no arguments" do
      namo = Namo.new
      _(namo.data).must_equal []
      _(namo.formulae).must_be_empty
    end

    it "accepts keyword formulae with no data" do
      namo = Namo.new(formulae: {y: proc{|r| r[:x] * 2}})
      _(namo.data).must_equal []
      _(namo.derived_dimensions).must_equal [:y]
    end

    it "wraps keyword formulae given as a Hash in a Formulae" do
      namo = Namo.new(formulae: {y: proc{|r| r[:x] * 2}})
      _(namo.formulae).must_be_kind_of Namo::Formulae
      _(namo.formulae.keys).must_equal [:y]
    end

    it "passes keyword formulae already given as a Formulae through unchanged" do
      formulae = Namo::Formulae.new({y: proc{|r| r[:x] * 2}})
      _(Namo.new(formulae: formulae).formulae).must_be_same_as formulae
    end

    it "honours an explicit empty positional array over the nil sentinel" do
      _(Namo.new([]).data).must_equal []
    end

    it "accepts data by keyword" do
      _(Namo.new(data: [{x: 1}]).data).must_equal [{x: 1}]
    end

    it "lets positional data win when both positional and keyword data are given" do
      _(Namo.new([{x: 1}], data: [{x: 2}]).data).must_equal [{x: 1}]
    end

    it "survives a round-trip through a set operator" do
      a = Namo.new([{x: 1}])
      b = Namo.new([{x: 2}])
      _((a + b).data).must_equal [{x: 1}, {x: 2}]
    end

    it "survives a round-trip through an Enumerable method" do
      namo = Namo.new([{x: 1}, {x: 2}])
      _(namo.select{|row| row[:x] > 1}.data).must_equal [{x: 2}]
    end
  end

  describe "#name" do
    it "stores a name passed by keyword" do
      _(Namo.new([{x: 1}], name: :foo).name).must_equal :foo
    end

    it "defaults to nil when no name is passed" do
      _(Namo.new([{x: 1}]).name).must_be_nil
    end

    it "is settable post-construction" do
      namo = Namo.new([{x: 1}])
      namo.name = :bar
      _(namo.name).must_equal :bar
    end

    it "is nil on a Namo derived from a set operator" do
      a = Namo.new([{x: 1}], name: :a)
      b = Namo.new([{x: 2}], name: :b)
      _((a + b).name).must_be_nil
    end

    it "is nil on a Namo derived from an Enumerable method" do
      namo = Namo.new([{x: 1}, {x: 2}], name: :original)
      _(namo.select{|row| row[:x] > 1}.name).must_be_nil
    end
  end

  describe "subclass side-effect guard" do
    before do
      @guard_class = Class.new(Namo) do
        def self.fired
          @fired ||= []
        end
        def initialize(positional_data = nil, data: [], formulae: {}, name: nil)
          super
          return unless name
          self.class.fired << name
        end
      end
    end

    it "fires guarded side effects for an explicitly named construction" do
      @guard_class.new(data: [{x: 1}], name: :foo)
      _(@guard_class.fired).must_equal [:foo]
    end

    it "skips guarded side effects for an unnamed construction" do
      @guard_class.new(data: [{x: 1}])
      _(@guard_class.fired).must_equal []
    end

    it "skips guarded side effects for an operator result" do
      a = @guard_class.new(data: [{x: 1}], name: :a)
      b = @guard_class.new(data: [{x: 2}], name: :b)
      @guard_class.fired.clear
      _((a + b).name).must_be_nil
      _(@guard_class.fired).must_equal []
    end
  end

  describe "#dimensions" do
    it "infers dimensions from hash keys" do
      _(sales.dimensions).must_equal [:product, :quarter, :price, :quantity]
    end

    it "includes derived dimensions after storage dimensions" do
      sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
      sales[:label] = proc{|r| "#{r[:product]}-#{r[:quarter]}"}
      _(sales.dimensions).must_equal [:product, :quarter, :price, :quantity, :revenue, :label]
    end

    it "reflects mutation on the next call" do
      sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
      _(sales.dimensions).must_include :revenue
      sales.detach(:revenue)
      _(sales.dimensions).wont_include :revenue
    end
  end

  describe "#data_dimensions" do
    it "returns only the storage keys" do
      sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
      _(sales.data_dimensions).must_equal [:product, :quarter, :price, :quantity]
    end
  end

  describe "#derived_dimensions" do
    it "returns only the formula keys" do
      sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
      _(sales.derived_dimensions).must_equal [:revenue]
    end

    it "is empty when no formulae are defined" do
      _(sales.derived_dimensions).must_equal []
    end
  end

  describe "#coordinates" do
    it "with no args returns a Hash of unique values for each dimension" do
      _(sales.coordinates).must_equal ({
        product: ['Widget', 'Gadget'],
        quarter: ['Q1', 'Q2'],
        price: [10.0, 25.0],
        quantity: [100, 150, 40, 60]
      })
    end

    it "0.6.0-style indexing still works" do
      _(sales.coordinates[:product]).must_equal ['Widget', 'Gadget']
      _(sales.coordinates[:quarter]).must_equal ['Q1', 'Q2']
    end

    it "with one arg returns just that column's unique values as an Array" do
      _(sales.coordinates(:product)).must_equal ['Widget', 'Gadget']
    end

    it "with one arg returns [nil] for an unknown dimension (nil values uniqued)" do
      _(sales.coordinates(:missing)).must_equal [nil]
    end

    it "with one arg evaluates a derived dimension" do
      sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
      _(sales.coordinates(:revenue)).must_equal [1000.0, 1500.0]
    end

    it "with multiple args returns a subset Hash" do
      _(sales.coordinates(:product, :quarter)).must_equal({
        product: ['Widget', 'Gadget'],
        quarter: ['Q1', 'Q2']
      })
    end

    it "with multiple args includes unknown dimensions as [nil]" do
      _(sales.coordinates(:product, :missing)).must_equal({
        product: ['Widget', 'Gadget'],
        missing: [nil]
      })
    end

    it "covers derived dimensions in the no-arg form" do
      sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
      _(sales.coordinates[:revenue]).must_equal [1000.0, 1500.0]
    end
  end

  describe "#values" do
    it "with no args returns a Hash of full sequences for each dimension" do
      _(sales.values).must_equal({
        product: ['Widget', 'Widget', 'Gadget', 'Gadget'],
        quarter: ['Q1', 'Q2', 'Q1', 'Q2'],
        price: [10.0, 10.0, 25.0, 25.0],
        quantity: [100, 150, 40, 60]
      })
    end

    it "with one arg returns just that column as an Array, preserving duplicates and order" do
      _(sales.values(:product)).must_equal ['Widget', 'Widget', 'Gadget', 'Gadget']
      _(sales.values(:price)).must_equal [10.0, 10.0, 25.0, 25.0]
    end

    it "with one arg returns an Array of nils for an unknown dimension (one nil per row)" do
      _(sales.values(:missing)).must_equal [nil, nil, nil, nil]
    end

    it "with one arg evaluates a derived dimension across all rows" do
      sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
      _(sales.values(:revenue)).must_equal [1000.0, 1500.0, 1000.0, 1500.0]
    end

    it "with multiple args returns a subset Hash" do
      _(sales.values(:product, :quarter)).must_equal({
        product: ['Widget', 'Widget', 'Gadget', 'Gadget'],
        quarter: ['Q1', 'Q2', 'Q1', 'Q2']
      })
    end

    it "with multiple args includes unknown dimensions as Arrays of nils" do
      _(sales.values(:product, :missing)).must_equal({
        product: ['Widget', 'Widget', 'Gadget', 'Gadget'],
        missing: [nil, nil, nil, nil]
      })
    end

    it "covers derived dimensions in the no-arg form" do
      sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
      _(sales.values[:revenue]).must_equal [1000.0, 1500.0, 1000.0, 1500.0]
    end
  end

  describe "access-scoped materialisation" do
    it "materialises a referenced column once per access, not once per referencing row" do
      calls = Hash.new(0)
      namo = Namo.new([{n: 1}, {n: 2}, {n: 3}])
      namo[:base] = proc{|row| calls[:base] += 1; row[:n] * 10}
      namo[:sum_base] = proc{|row, namo| namo.values(:base).sum}
      _(namo.values(:sum_base)).must_equal [60, 60, 60]
      _(calls[:base]).must_equal 3
    end

    it "retains nothing across accesses — a later access recomputes from current state" do
      namo = Namo.new([{n: 1}, {n: 2}])
      namo[:total] = proc{|row, namo| namo.values(:n).sum}
      _(namo.values(:total)).must_equal [3, 3]
      namo.data << {n: 4}
      _(namo.values(:total)).must_equal [7, 7, 7]
    end

    it "clears the access scope when materialisation raises, leaving later accesses working" do
      namo = Namo.new([{n: 1}])
      namo[:boom] = proc{|row| raise 'materialisation blew up'}
      _(->{namo.values(:boom)}).must_raise RuntimeError
      namo[:ok] = proc{|row| row[:n]}
      _(namo.values(:ok)).must_equal [1]
    end

    it "keeps one scope when a formula's nested values call runs during a multi-dimension access" do
      calls = 0
      namo = Namo.new([{x: 1}, {x: 2}, {x: 3}])
      namo[:base] = proc{|row| calls += 1; row[:x] * 2}
      namo[:agg] = proc{|row, namo| namo.values(:base).first}
      # :agg's formula calls values(:base) mid-materialisation; that nested call must
      # reuse the open scope, not reset it, so the :x column that follows still builds.
      _(namo.values(:agg, :x)).must_equal({agg: [2, 2, 2], x: [1, 2, 3]})
      _(calls).must_equal 3
    end

    it "reads a frozen Namo, the scope being held off the receiver" do
      namo = Namo.new([{x: 1}, {x: 2}])
      namo[:double] = proc{|row| row[:x] * 2}
      namo[:total] = proc{|row, namo| namo.values(:double).sum}
      namo.freeze
      _(namo.values(:total)).must_equal [6, 6]
      _(namo.coordinates(:double)).must_equal [2, 4]
      _(namo.to_a).must_equal [{x: 1, double: 2, total: 6}, {x: 2, double: 4, total: 6}]
    end

    it "gives each thread reading one Namo a scope of its own" do
      namo = Namo.new([{n: 1}])
      entered, released = Queue.new, Queue.new
      holder = nil
      namo[:held] = proc{|row| entered << true; released.pop; row[:n]}
      # :reader's formula lets the holding thread's access finish mid-way through this
      # one, which must leave this access's scope standing for the :n that follows.
      namo[:reader] = proc{|row| released << true; holder.join; row[:n]}
      holder = Thread.new{namo.values(:held)}
      entered.pop
      _(namo.values(:reader, :n)).must_equal({reader: [1], n: [1]})
      _(holder.value).must_equal [1]
    end
  end

  describe "#to_h" do
    it "returns the full values Hash" do
      _(sales.to_h).must_equal sales.values
    end
  end

  describe "aspect consistency" do
    it "satisfies coordinates(dim) == values(dim).uniq for each dimension" do
      sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
      sales.dimensions.each do |dim|
        _(sales.coordinates(dim)).must_equal sales.values(dim).uniq
      end
    end
  end

  describe "live-view semantics" do
    it "reflects added rows on next call" do
      _(sales.values(:product)).must_equal ['Widget', 'Widget', 'Gadget', 'Gadget']
      sales.data << {product: 'Thingo', quarter: 'Q3', price: 5.0, quantity: 10}
      _(sales.values(:product)).must_equal ['Widget', 'Widget', 'Gadget', 'Gadget', 'Thingo']
    end

    it "reflects added formulae on next call" do
      _(sales.derived_dimensions).must_equal []
      sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
      _(sales.derived_dimensions).must_equal [:revenue]
      _(sales.coordinates(:revenue)).must_equal [1000.0, 1500.0]
    end
  end

  describe "#[]" do
    context "selection" do
      it "selects by single coordinate" do
        result = sales[product: 'Widget']
        _(result.coordinates[:product]).must_equal ['Widget']
        _(result.to_a.count).must_equal 2
        _(result.to_a.map{|row| row[:product]}).must_equal ['Widget', 'Widget']
      end

      it "selects by array of coordinates" do
        result = sales[quarter: ['Q1']]
        _(result.coordinates[:quarter]).must_equal ['Q1']
        _(result.to_a.count).must_equal 2
      end

      it "selects by multiple dimensions" do
        result = sales[product: 'Widget', quarter: 'Q1']
        _(result.to_a.count).must_equal 1
        _(result.to_a).must_equal [{product: 'Widget', quarter: 'Q1', price: 10.0, quantity: 100}]
      end

      it "returns a Namo instance" do
        result = sales[product: 'Widget']
        _(result.coordinates[:product]).must_equal ['Widget']
      end
    end

    context "projection" do
      it "projects to named dimensions" do
        result = sales[:product, :price]
        _(result.dimensions).must_equal [:product, :price]
        _(result.coordinates[:product]).must_equal ['Widget', 'Gadget']
        _(result.to_a.count).must_equal 4
      end
    end

    context "selection and projection" do
      it "can use them together" do
        result = sales[:price, product: 'Widget']
        _(result.to_a.count).must_equal 2
        _(result.to_a).must_equal [{price: 10.0}, {price: 10.0}]
      end

      it "can chain them" do
        result = sales[product: 'Widget'][:price]
        _(result.to_a.count).must_equal 2
        _(result.to_a).must_equal [{price: 10.0}, {price: 10.0}]
      end
    end

    context "contraction" do
      it "removes named dimensions" do
        result = sales[-:price, -:quantity]
        _(result.dimensions).must_equal [:product, :quarter]
        _(result.to_a.count).must_equal 4
        _(result.to_a.first).must_equal({product: 'Widget', quarter: 'Q1'})
      end

      it "removes a single dimension" do
        result = sales[-:price]
        _(result.dimensions).must_equal [:product, :quarter, :quantity]
        _(result.to_a.count).must_equal 4
      end

      it "raises when mixing projection and contraction" do
        _ { sales[:product, -:price] }.must_raise ArgumentError
      end

      it "carries formulae through contraction" do
        sales[:label] = proc{|r| "#{r[:product]}-#{r[:quarter]}"}
        result = sales[-:price, -:quantity]
        _(result.map{|row| row[:label]}).must_equal [
          'Widget-Q1', 'Widget-Q2', 'Gadget-Q1', 'Gadget-Q2'
        ]
      end
    end

    context "selection and contraction" do
      it "can use them together" do
        result = sales[-:price, -:quantity, product: 'Widget']
        _(result.to_a.count).must_equal 2
        _(result.to_a).must_equal [
          {product: 'Widget', quarter: 'Q1'},
          {product: 'Widget', quarter: 'Q2'}
        ]
      end

      it "can chain them" do
        result = sales[product: 'Widget'][-:price, -:quantity]
        _(result.to_a.count).must_equal 2
        _(result.to_a).must_equal [
          {product: 'Widget', quarter: 'Q1'},
          {product: 'Widget', quarter: 'Q2'}
        ]
      end
    end

    context "proc selection" do
      it "selects rows where the proc returns truthy" do
        result = sales[price: ->(v){v < 15.0}]
        _(result.to_a.count).must_equal 2
        _(result.to_a.map{|row| row[:product]}).must_equal ['Widget', 'Widget']
      end

      it "selects on multiple proc dimensions" do
        result = sales[price: ->(v){v < 30.0}, quantity: ->(v){v > 50}]
        _(result.to_a).must_equal [
          {product: 'Widget', quarter: 'Q1', price: 10.0, quantity: 100},
          {product: 'Widget', quarter: 'Q2', price: 10.0, quantity: 150},
          {product: 'Gadget', quarter: 'Q2', price: 25.0, quantity: 60}
        ]
      end

      it "composes with projection in a single call" do
        result = sales[:product, :price, price: ->(v){v < 15.0}]
        _(result.to_a).must_equal [
          {product: 'Widget', price: 10.0},
          {product: 'Widget', price: 10.0}
        ]
      end

      it "composes with contraction in a single call" do
        result = sales[-:quantity, price: ->(v){v < 15.0}]
        _(result.to_a).must_equal [
          {product: 'Widget', quarter: 'Q1', price: 10.0},
          {product: 'Widget', quarter: 'Q2', price: 10.0}
        ]
      end

      it "selects on a formula-defined dimension" do
        sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
        result = sales[revenue: ->(v){v >= 1500.0}]
        _(result.to_a).must_equal [
          {product: 'Widget', quarter: 'Q2', price: 10.0, quantity: 150, revenue: 1500.0},
          {product: 'Gadget', quarter: 'Q2', price: 25.0, quantity: 60, revenue: 1500.0}
        ]
      end
    end

    context "regex selection" do
      it "selects by regex against String values" do
        result = sales[product: /^W/]
        _(result.to_a.count).must_equal 2
        _(result.to_a.map{|row| row[:product]}).must_equal ['Widget', 'Widget']
      end

      it "supports case-insensitive matching" do
        result = sales[product: /widget/i]
        _(result.to_a.count).must_equal 2
      end

      it "supports alternation" do
        result = sales[product: /Widget|Gadget/]
        _(result.to_a.count).must_equal 4
      end

      it "coerces non-String values via to_s" do
        result = sales[quantity: /^1/]
        _(result.to_a.map{|row| row[:quantity]}).must_equal [100, 150]
      end

      it "composes with an exact value on another dimension" do
        result = sales[product: /^W/, quarter: 'Q1']
        _(result.to_a).must_equal [
          {product: 'Widget', quarter: 'Q1', price: 10.0, quantity: 100}
        ]
      end

      it "composes with projection in a single call" do
        result = sales[:product, :quarter, product: /^W/]
        _(result.to_a).must_equal [
          {product: 'Widget', quarter: 'Q1'},
          {product: 'Widget', quarter: 'Q2'}
        ]
      end

      it "composes with contraction in a single call" do
        result = sales[-:price, -:quantity, product: /^W/]
        _(result.to_a).must_equal [
          {product: 'Widget', quarter: 'Q1'},
          {product: 'Widget', quarter: 'Q2'}
        ]
      end

      it "selects on a formula-defined dimension" do
        sales[:label] = proc{|r| "#{r[:product]}-#{r[:quarter]}"}
        result = sales[label: /Widget/]
        _(result.to_a.count).must_equal 2
        _(result.map{|row| row[:label]}).must_equal ['Widget-Q1', 'Widget-Q2']
      end
    end

    context "range selection" do
      it "selects rows whose value falls within the range" do
        result = sales[price: 5.0..15.0]
        _(result.to_a.count).must_equal 2
        _(result.to_a.map{|row| row[:product]}).must_equal ['Widget', 'Widget']
      end

      it "supports beginless and endless ranges" do
        _(sales[price: ..15.0].to_a.count).must_equal 2
        _(sales[quantity: 100..].to_a.count).must_equal 2
      end

      it "supports beginless and endless ranges of Dates" do
        dated = Namo.new([
          {date: Date.new(2026, 1, 1), close: 1},
          {date: Date.new(2026, 1, 2), close: 2},
          {date: Date.new(2026, 1, 3), close: 3},
        ])
        _(dated[date: ..Date.new(2026, 1, 2)].values(:close)).must_equal [1, 2]
        _(dated[date: Date.new(2026, 1, 2)..].values(:close)).must_equal [2, 3]
      end

      it "supports beginless and endless ranges of Strings" do
        dated = Namo.new([
          {date: "2026-01-01", close: 1},
          {date: "2026-01-02", close: 2},
          {date: "2026-01-03", close: 3},
        ])
        _(dated[date: .."2026-01-02"].values(:close)).must_equal [1, 2]
        _(dated[date: "2026-01-02"..].values(:close)).must_equal [2, 3]
      end

      it "windows a two-arity formula over Dates" do
        dated = Namo.new([
          {date: Date.new(2026, 1, 1), close: 1},
          {date: Date.new(2026, 1, 2), close: 2},
          {date: Date.new(2026, 1, 3), close: 3},
        ])
        dated[:running] = proc{|row, namo| namo[date: ..row[:date]].values(:close).sum}
        _(dated.values(:running)).must_equal [1, 3, 6]
      end

      it "composes with projection in a single call" do
        result = sales[:product, :quantity, quantity: 50..120]
        _(result.to_a).must_equal [
          {product: 'Widget', quantity: 100},
          {product: 'Gadget', quantity: 60}
        ]
      end

      it "selects on a formula-defined dimension" do
        sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
        result = sales[revenue: 1200.0..]
        _(result.to_a).must_equal [
          {product: 'Widget', quarter: 'Q2', price: 10.0, quantity: 150, revenue: 1500.0},
          {product: 'Gadget', quarter: 'Q2', price: 25.0, quantity: 60, revenue: 1500.0}
        ]
      end
    end

    context "mixed proc and regex selection" do
      it "combines a proc and a regex across dimensions" do
        result = sales[product: /^W/, quantity: ->(v){v > 100}]
        _(result.to_a).must_equal [
          {product: 'Widget', quarter: 'Q2', price: 10.0, quantity: 150}
        ]
      end
    end

    context "selection on data dimensions and on formulae alike" do
      {
        'a value' => [:product, 'Widget', [100, 150]],
        'an Array' => [:quarter, ['Q1'], [100, 40]],
        'a bounded Range' => [:quantity, 50..120, [100, 60]],
        'an endless Range' => [:price, 20.0.., [40, 60]],
        'a beginless Range' => [:quantity, ..100, [100, 40, 60]],
        'a Proc' => [:quantity, ->(v){v > 50}, [100, 150, 60]],
        'a Regexp' => [:product, /^G/, [40, 60]],
        'a Regexp against a number' => [:price, /^10/, [100, 150]],
        'nil on a missing dimension' => [:missing, nil, [100, 150, 40, 60]],
      }.each do |kind, (dimension, coordinate, quantities)|
        it "selects the same rows by #{kind} on a data dimension as on a formula giving its values" do
          sales[:mirror] = proc{|row| row[dimension]}
          _(sales[dimension => coordinate].values(:quantity)).must_equal quantities
          _(sales[mirror: coordinate].values(:quantity)).must_equal quantities
        end
      end

      it "selects as plain Ruby does by every kind on data dimensions at once" do
        expected = sample_data.select do |row|
          row[:product].match?(/^W/) && ['Q1', 'Q2'].include?(row[:quarter]) && (120..).cover?(row[:quantity]) && row[:price] == 10.0
        end
        _(sales[product: /^W/, quarter: ['Q1', 'Q2'], quantity: 120.., price: 10.0].data).must_equal expected
      end

      it "selects as plain Ruby does on data dimensions and formulae mixed, in either order" do
        sales[:revenue] = proc{|row| row[:price] * row[:quantity]}
        expected = sample_data.select{|row| row[:quarter] == 'Q1' && row[:price] * row[:quantity] >= 1000.0}
        _(sales[quarter: 'Q1', revenue: 1000.0..].data).must_equal expected
        _(sales[revenue: 1000.0.., quarter: 'Q1'].data).must_equal expected
      end

      it "calls a Proc selector once for each row reaching it, in order, after the selectors before it" do
        seen = []
        sales[product: 'Gadget', quantity: ->(v){seen << v}]
        _(seen).must_equal [40, 60]
      end

      it "calls a Proc selector on a formula once for each row reaching it, after a data selector before it" do
        sales[:revenue] = proc{|row| row[:price] * row[:quantity]}
        seen = []
        sales[quarter: 'Q2', revenue: ->(v){seen << v}]
        _(seen).must_equal [1500.0, 1500.0]
      end

      it "selects through the formula where stored rows carry a key of the same name" do
        sales[:doubled] = proc{|row| row[:quantity] * 2}
        sales.data.each{|row| row[:doubled] = 0}
        _(sales[doubled: 200].values(:quantity)).must_equal [100]
      end

      it "selects on a collection-scoped formula over the whole Namo" do
        sales[:share] = proc{|row, namo| row[:quantity].to_f / namo.values(:quantity).sum}
        _(sales[share: 0.3..].values(:quantity)).must_equal [150]
      end

      it "projects a collection-scoped formula over the rows selected" do
        sales[:share] = proc{|row, namo| row[:quantity].to_f / namo.values(:quantity).sum}
        _(sales[:quantity, :share, product: 'Widget'].values(:share)).must_equal [0.4, 0.6]
      end
    end

    context "neither names nor selections" do
      it "holds its rows in an Array of its own" do
        _(sales[].data).must_equal sales.data
        _(sales[].data).wont_be_same_as sales.data
      end
    end
  end

  describe "#[]= formulae" do
    it "defines a formula" do
      sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
      _(sales[:product, :quarter, :revenue].to_a).must_equal [
        {product: "Widget", quarter: "Q1", revenue: 1000.0},
        {product: "Widget", quarter: "Q2", revenue: 1500.0},
        {product: "Gadget", quarter: "Q1", revenue: 1000.0},
        {product: "Gadget", quarter: "Q2", revenue: 1500.0}
      ]
    end

    it "composes formulae" do
      sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
      sales[:cost] = proc{|r| r[:quantity] * 4.0}
      sales[:profit] = proc{|r| r[:revenue] - r[:cost]}
      _(sales[:product, :quarter, :profit].data).must_equal [
        {product: "Widget", quarter: "Q1", profit: 600.0},
        {product: "Widget", quarter: "Q2", profit: 900.0},
        {product: "Gadget", quarter: "Q1", profit: 840.0},
        {product: "Gadget", quarter: "Q2", profit: 1260.0}
      ]
    end

    it "works with chained selection and projection" do
      sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
      result = sales[product: 'Widget'][:product, :quarter, :revenue]
      _(result.to_a).must_equal [
        {product: "Widget", quarter: "Q1", revenue: 1000.0},
        {product: "Widget", quarter: "Q2", revenue: 1500.0}
      ]
    end

    it "works with single-call selection and projection" do
      sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
      result = sales[:product, :revenue, product: 'Widget']
      _(result.to_a).must_equal [
        {product: "Widget", revenue: 1000.0},
        {product: "Widget", revenue: 1500.0}
      ]
    end

    it "carries formulae through selection" do
      sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
      widgets = sales[product: 'Widget']
      _(widgets[:revenue].to_a).must_equal [{revenue: 1000.0}, {revenue: 1500.0}]
    end

    it "projects formula with context dimensions" do
      sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
      result = sales[:product, :quarter, :revenue]
      _(result.to_a).must_equal [
        {product: 'Widget', quarter: 'Q1', revenue: 1000.0},
        {product: 'Widget', quarter: 'Q2', revenue: 1500.0},
        {product: 'Gadget', quarter: 'Q1', revenue: 1000.0},
        {product: 'Gadget', quarter: 'Q2', revenue: 1500.0}
      ]
    end
  end

  describe "#[]= polymorphic dispatch" do
    it "registers a formula when assigned a proc (existing behaviour preserved)" do
      namo = Namo.new([{price: 10.0, quantity: 100}])
      namo[:revenue] = proc{|r| r[:price] * r[:quantity]}
      _(namo.derived_dimensions).must_include :revenue
      _(namo.values(:revenue)).must_equal [1000.0]
    end

    it "clears any data column of the same name when assigned a proc" do
      namo = Namo.new([{x: 1}, {x: 2}])
      _(namo.data_dimensions).must_include :x
      namo[:x] = proc{|r| 99}
      _(namo.data_dimensions).wont_include :x
      _(namo.derived_dimensions).must_include :x
      _(namo.values(:x)).must_equal [99, 99]
    end

    it "broadcasts a scalar to every row" do
      namo = Namo.new([{a: 1}, {a: 2}, {a: 3}])
      namo[:status] = 'active'
      _(namo.values(:status)).must_equal ['active', 'active', 'active']
    end

    it "clears any formula of the same name when assigned a scalar" do
      namo = Namo.new([{price: 10.0, quantity: 100}])
      namo[:revenue] = proc{|r| r[:price] * r[:quantity]}
      namo[:revenue] = 0
      _(namo.derived_dimensions).wont_include :revenue
      _(namo.data_dimensions).must_include :revenue
      _(namo.values(:revenue)).must_equal [0]
    end

    it "broadcasts an array as the value (array is not a proc)" do
      namo = Namo.new([{a: 1}, {a: 2}])
      namo[:weights] = [1, 2, 3]
      _(namo.values(:weights)).must_equal [[1, 2, 3], [1, 2, 3]]
    end

    it "registers a formula when assigned a Method (responds to call)" do
      calculator = Object.new
      def calculator.revenue(row); row[:price] * row[:quantity]; end
      namo = Namo.new([{price: 10.0, quantity: 100}, {price: 5.0, quantity: 200}])
      namo[:revenue] = calculator.method(:revenue)
      _(namo.derived_dimensions).must_include :revenue
      _(namo.data_dimensions).wont_include :revenue
      _(namo.values(:revenue)).must_equal [1000.0, 1000.0]
    end

    it "registers a formula when assigned a lambda (responds to call)" do
      namo = Namo.new([{x: 1}, {x: 2}])
      namo[:doubled] = ->(r){r[:x] * 2}
      _(namo.derived_dimensions).must_include :doubled
      _(namo.data_dimensions).wont_include :doubled
      _(namo.values(:doubled)).must_equal [2, 4]
    end

    it "is last-write-wins: scalar then proc leaves a formula only" do
      namo = Namo.new([{y: 7}])
      namo[:x] = 5
      namo[:x] = proc{|r| r[:y]}
      _(namo.derived_dimensions).must_include :x
      _(namo.data_dimensions).wont_include :x
      _(namo.values(:x)).must_equal [7]
    end

    it "is last-write-wins: proc then scalar leaves a broadcast value only" do
      namo = Namo.new([{y: 7}])
      namo[:x] = proc{|r| r[:y]}
      namo[:x] = 5
      _(namo.data_dimensions).must_include :x
      _(namo.derived_dimensions).wont_include :x
      _(namo.values(:x)).must_equal [5]
    end

    it "surfaces a proc-assigned name as derived, not data, exactly once in dimensions" do
      namo = Namo.new([{x: 1}, {x: 2}])
      namo[:x] = proc{|r| 99}
      _(namo.data_dimensions).wont_include :x
      _(namo.derived_dimensions).must_include :x
      _(namo.dimensions.count(:x)).must_equal 1
    end

    it "surfaces a scalar-assigned name as data, not derived, exactly once in dimensions" do
      namo = Namo.new([{x: 1}])
      namo[:rev] = proc{|r| r[:x]}
      namo[:rev] = 5
      _(namo.data_dimensions).must_include :rev
      _(namo.derived_dimensions).wont_include :rev
      _(namo.dimensions.count(:rev)).must_equal 1
    end

    it "does not walk rows to clear when no data column of that name exists" do
      namo = Namo.new([{a: 1}])
      namo[:b] = proc{|r| r[:a]}
      _(namo.derived_dimensions).must_include :b
      _(namo.values(:b)).must_equal [1]
    end

    it "handles an empty Namo without error" do
      namo = Namo.new([])
      namo[:x] = proc{|r| 1}
      _(namo.derived_dimensions).must_include :x
    end
  end

  describe "formularies" do
    let(:flow_data) do
      [
        {date: 1, buys: 60, sells: 40},
        {date: 2, buys: 80, sells: 120},
        {date: 3, buys: 75, sells: 75},
      ]
    end

    let(:delta) do
      Module.new do
        include Namo::Formulary
        def signed_volume(row); row[:buys] - row[:sells]; end
        def cum_delta(row, namo); namo[date: ..row[:date]].values(:signed_volume).sum; end
        def scaled_volume(row, namo, factor); (row[:buys] + row[:sells]) * factor; end
        private
        def helper(row); row[:buys]; end
      end
    end

    let(:untagged) do
      Module.new do
        def signed_volume(row); 0; end
      end
    end

    let(:flows) do
      Namo.new(flow_data).attach(delta)
    end

    describe "#attach" do
      it "returns the Namo" do
        namo = Namo.new(flow_data)
        _(namo.attach(delta)).must_be_same_as namo
      end

      it "raises ArgumentError for a module not tagged Namo::Formulary" do
        _(proc{Namo.new(flow_data).attach(untagged)}).must_raise ArgumentError
      end
    end

    describe "#attach!" do
      it "attaches as attach does for a non-colliding module" do
        namo = Namo.new(flow_data)
        _(namo.attach!(delta)).must_be_same_as namo
        _(namo.values(:signed_volume)).must_equal [20, -40, 0]
      end

      it "evicts a colliding data column and registers the formulary method in its place" do
        widened = Namo.new(flow_data.map{|row| row.merge(signed_volume: 999)})
        widened.attach!(delta)
        _(widened.data_dimensions).wont_include :signed_volume
        _(widened.derived_dimensions).must_include :signed_volume
        _(widened.dimensions.count(:signed_volume)).must_equal 1
      end

      it "agrees across all access paths on the evicted-then-derived name" do
        widened = Namo.new(flow_data.map{|row| row.merge(signed_volume: 999)})
        widened.attach!(delta)
        _(widened.values(:signed_volume)).must_equal [20, -40, 0]
        _(widened.entries.first[:signed_volume]).must_equal 20
        _(widened[signed_volume: 20].values(:date)).must_equal [1]
      end

      it "evicts every colliding column when several collide" do
        clash = Module.new do
          include Namo::Formulary
          def buys(row); row[:date] * 2; end
          def sells(row); row[:date] * 3; end
        end
        namo = Namo.new(flow_data)
        namo.attach!(clash)
        _(namo.data_dimensions).wont_include :buys
        _(namo.data_dimensions).wont_include :sells
        _(namo.derived_dimensions).must_include :buys
        _(namo.derived_dimensions).must_include :sells
        _(namo.values(:buys)).must_equal [2, 4, 6]
        _(namo.values(:sells)).must_equal [3, 6, 9]
      end

      it "leaves the data untouched when the module does not collide" do
        namo = Namo.new(flow_data)
        namo.attach!(delta)
        _(namo.values(:buys)).must_equal [60, 80, 75]
        _(namo.values(:sells)).must_equal [40, 120, 75]
      end

      it "raises through attach (the guarded form) where attach! evicts" do
        widened = Namo.new(flow_data.map{|row| row.merge(signed_volume: 999)})
        _(proc{widened.attach(delta)}).must_raise ArgumentError
      end
    end

    describe "#<<" do
      it "attaches a formulary, the same as #attach" do
        namo = Namo.new(flow_data)
        namo << delta
        _(namo.values(:signed_volume)).must_equal [20, -40, 0]
      end

      it "returns the Namo for chaining" do
        namo = Namo.new(flow_data)
        _(namo << delta).must_be_same_as namo
      end

      it "appends a Hash as a data row" do
        namo = Namo.new(flow_data)
        namo << {date: 4, buys: 10, sells: 5}
        _(namo.values(:date)).must_equal [1, 2, 3, 4]
        _(namo.values(:buys)).must_equal [60, 80, 75, 10]
      end

      it "returns the Namo when appending a row" do
        namo = Namo.new(flow_data)
        _(namo << {date: 4, buys: 10, sells: 5}).must_be_same_as namo
      end

      it "appends a Row's underlying hash as a data row" do
        namo = Namo.new(flow_data)
        row = Namo.new([{date: 4, buys: 10, sells: 5}]).entries.first
        namo << row
        _(namo.values(:date)).must_equal [1, 2, 3, 4]
      end

      it "raises a TypeError on a whole Namo, which is +'s job" do
        namo = Namo.new(flow_data)
        _(proc{namo << Namo.new(flow_data)}).must_raise TypeError
      end

      it "raises a TypeError on a bare callable, which is []='s job" do
        namo = Namo.new(flow_data)
        _(proc{namo << ->(row){row[:buys]}}).must_raise TypeError
      end

      it "chains mixed arms: rows and a formulary" do
        namo = Namo.new(flow_data)
        namo << {date: 4, buys: 10, sells: 5} << delta << {date: 5, buys: 0, sells: 0}
        _(namo.values(:date)).must_equal [1, 2, 3, 4, 5]
        _(namo.values(:signed_volume)).must_equal [20, -40, 0, 5, 0]
      end

      it "raises an ArgumentError when an appended Hash's keys collide with a formula" do
        namo = Namo.new(flow_data).attach(delta)
        error = _(proc{namo << {date: 4, buys: 10, sells: 5, signed_volume: 999}}).must_raise ArgumentError
        _(error.message).must_match(/signed_volume/)
      end

      it "raises likewise when an appended Row's keys collide with a formula" do
        namo = Namo.new(flow_data).attach(delta)
        row = Namo.new([{date: 4, buys: 10, sells: 5, signed_volume: 999}]).entries.first
        _(proc{namo << row}).must_raise ArgumentError
      end
    end

    describe "#derived_dimensions" do
      it "lists the formulary's public methods alongside store keys, unique" do
        _(flows.derived_dimensions.sort).must_equal [:cum_delta, :scaled_volume, :signed_volume]
      end

      it "does not surface a private helper" do
        _(flows.derived_dimensions).wont_include :helper
      end

      it "is empty for a vanilla Namo — no Namo public API leaks as a dimension" do
        _(Namo.new(flow_data).derived_dimensions).must_equal []
      end
    end

    describe "resolution" do
      it "resolves a row-scoped formulary method through values" do
        _(flows.values(:signed_volume)).must_equal [20, -40, 0]
      end

      it "resolves a row-scoped formulary method through a Row" do
        _(flows.entries.first[:signed_volume]).must_equal 20
      end

      it "selects on a formulary-defined dimension" do
        _(flows[signed_volume: 20].values(:date)).must_equal [1]
      end

      it "windows a two-arity formulary method over the yielding Namo" do
        _(flows.values(:cum_delta)).must_equal [20, -20, -20]
      end

      it "raises the collection-scoped-context error on a Row built without a Namo" do
        row = Namo::Row.new(flow_data.first, flows.formulae)
        _(proc{row[:cum_delta]}).must_raise ArgumentError
      end
    end

    describe "parameterised formulary method" do
      it "is omitted from no-arg bulk views" do
        _(flows.values.keys).wont_include :scaled_volume
      end

      it "raises when named directly with no argument" do
        _(proc{flows.values(:scaled_volume)}).must_raise ArgumentError
      end

      it "materialises through a row-scoped wrapper that supplies the argument" do
        flows[:double_flow] = ->(r){r[:scaled_volume, 2]}
        _(flows.values(:double_flow)).must_equal [200, 400, 300]
      end
    end

    describe "live re-attachment" do
      it "resolves to the most-recently attached formulary on a name collision" do
        alt = Module.new do
          include Namo::Formulary
          def signed_volume(row); row[:buys]; end
        end
        namo = Namo.new(flow_data).attach(delta).attach(alt)
        _(namo.values(:signed_volume)).must_equal [60, 80, 75]
      end
    end

    describe "precedence" do
      it "lets an instance []= formula shadow a formulary method of the same name" do
        flows[:signed_volume] = ->(r){0}
        _(flows.values(:signed_volume)).must_equal [0, 0, 0]
      end
    end

    describe "carry-through" do
      it "carries the formulary live through selection" do
        _(flows.select{|row| row[:date] >= 2}.values(:signed_volume)).must_equal [-40, 0]
      end

      it "carries the formulary live through projection by selection" do
        _(flows[date: 1..2].values(:signed_volume)).must_equal [20, -40]
      end

      it "carries the formulary through concatenation" do
        _((flows + Namo.new(flow_data)).derived_dimensions).must_include :signed_volume
      end
    end

    describe "materialising a formulary dimension by projection" do
      it "lists the name once, as data, not derived" do
        proj = flows[:date, :signed_volume]
        _(proj.data_dimensions).must_include :signed_volume
        _(proj.derived_dimensions).wont_include :signed_volume
        _(proj.dimensions.count(:signed_volume)).must_equal 1
      end

      it "reads the snapshot, not a recomputation, on per-Row access" do
        proj = flows[:date, :signed_volume]
        _(proj.entries.first[:signed_volume]).must_equal 20
        _(proj.values(:signed_volume)).must_equal [20, -40, 0]
      end

      it "raises when a formulary method collides with a data dimension" do
        widened = Namo.new(flow_data.map{|row| row.merge(signed_volume: 999)})
        error = _(proc{widened.attach(delta)}).must_raise ArgumentError
        _(error.message).must_match(/signed_volume/)
      end
    end

    describe "#===" do
      it "is not === to a vanilla Namo of the same data dimensions" do
        _(flows === Namo.new(flow_data)).must_equal false
      end

      it "is === to a Namo exposing the same names via []=" do
        other = Namo.new(flow_data)
        other[:signed_volume] = ->(r){0}
        other[:cum_delta] = ->(r, n){0}
        other[:scaled_volume] = ->(r, n, f){0}
        _(flows === other).must_equal true
      end
    end

    describe "#detach" do
      it "returns the Namo" do
        _(flows.detach(:signed_volume)).must_be_same_as flows
      end

      it "removes a formula from the queryable namespace" do
        namo = Namo.new(flow_data)
        namo[:revenue] = proc{|r| r[:buys]}
        namo.detach(:revenue)
        _(namo.derived_dimensions).wont_include :revenue
        _(namo.values(:revenue)).must_equal [nil, nil, nil]
      end

      it "leaves other formulae resolving" do
        namo = Namo.new(flow_data)
        namo[:revenue] = proc{|r| r[:buys]}
        namo[:tally] = proc{|r| r[:sells]}
        namo.detach(:revenue)
        _(namo.values(:tally)).must_equal [40, 120, 75]
      end

      it "removes an attached formulary's methods via the Module arm" do
        flows.detach(delta)
        _(flows.derived_dimensions).must_equal []
      end

      it "never exposed the formulary's private helper" do
        _(flows.derived_dimensions).wont_include :helper
      end

      it "never touches data — a data dimension is a no-op" do
        flows.detach(:date)
        _(flows.data_dimensions).must_include :date
        _(flows.values(:date)).must_equal [1, 2, 3]
      end

      it "is a no-op on an absent name, returning the Namo" do
        _(flows.detach(:missing)).must_be_same_as flows
        _(flows.values(:signed_volume)).must_equal [20, -40, 0]
      end

      it "raises TypeError on a non-Symbol non-Module" do
        _(proc{flows.detach("signed_volume")}).must_raise TypeError
      end

      it "raises ArgumentError on an untagged module" do
        _(proc{flows.detach(untagged)}).must_raise ArgumentError
      end
    end

    describe "private support methods" do
      it "resolves a public formulary method through its private helper" do
        namo = Namo.new(flow_data).attach(SupportedFlow)
        _(namo.values(:net_volume)).must_equal [20, -40, 0]
        _(namo.derived_dimensions).must_equal [:net_volume]
      end

      it "resolves an anonymous formulary's public method through its private helper (carrier-collected, host-resolved)" do
        anonymous = Module.new do
          include Namo::Formulary
          def net_volume(row); gross(row) - row[:sells] * 2; end
          private
          def gross(row); row[:buys] + row[:sells]; end
        end
        namo = Namo.new(flow_data).attach(anonymous)
        _(namo.values(:net_volume)).must_equal [20, -40, 0]
      end

      it "lets a later-attached formulary's same-named private helper shadow the earlier one (single shared host)" do
        shadower = Module.new do
          include Namo::Formulary
          def momentum(row); 0; end
          private
          def gross(row); 0; end
        end
        namo = Namo.new(flow_data).attach(SupportedFlow).attach(shadower)
        _(namo.values(:net_volume)).must_equal [-80, -240, -150]
      end
    end
  end

  describe "formularies via class include" do
    let(:flow_data) do
      [{buys: 60, sells: 40}]
    end

    let(:indicators) do
      Module.new do
        include Namo::Formulary
        def signed_volume(row); row[:buys] - row[:sells]; end
        def label(row); "indicators"; end
        private
        def helper(row); row[:buys]; end
      end
    end

    let(:scoring) do
      Module.new do
        include Namo::Formulary
        def momentum(row); row[:buys] + row[:sells]; end
        def label(row); "scoring"; end
      end
    end

    let(:analysis_class) do
      klass = Class.new(Namo)
      klass.include(indicators)
      klass.include(scoring)
      klass
    end

    it "lists an included formulary's public methods as derived dimensions" do
      _(analysis_class.new(flow_data).derived_dimensions.sort).must_equal [:label, :momentum, :signed_volume]
    end

    it "excludes a private helper" do
      _(analysis_class.new(flow_data).derived_dimensions).wont_include :helper
    end

    it "resolves an included formulary method" do
      _(analysis_class.new(flow_data).values(:signed_volume)).must_equal [20]
    end

    it "lets the most-recently included formulary win on a name collision" do
      _(analysis_class.new(flow_data).values(:label)).must_equal ["scoring"]
    end

    it "raises at construction when an included formulary collides with a data dimension" do
      clash = Module.new do
        include Namo::Formulary
        def buys(row); 0; end
      end
      klass = Class.new(Namo)
      klass.include(clash)
      _(proc{klass.new([{buys: 5}])}).must_raise ArgumentError
    end

    it "reaches an instance built before a later include only through attach" do
      klass = Class.new(Namo)
      instance = klass.new(flow_data)
      klass.include(scoring)
      _(instance.derived_dimensions).wont_include :momentum
      _(klass.new(flow_data).derived_dimensions).must_include :momentum
      instance.attach(scoring)
      _(instance.derived_dimensions).must_include :momentum
    end
  end

  describe "#[]= two-arity formulae" do
    let(:price_data) do
      [
        {symbol: 'AAA', date: 1, close: 10.0},
        {symbol: 'AAA', date: 2, close: 20.0},
        {symbol: 'AAA', date: 3, close: 30.0},
      ]
    end

    let(:prices) do
      Namo.new(price_data)
    end

    # A simple moving average: the mean close over the rows of the same symbol
    # up to and including the current row's date, computed against the Namo the
    # row belongs to.
    let(:sma) do
      ->(row, namo){
        window = namo[symbol: row[:symbol], date: ->(d){d <= row[:date]}]
        window.values(:close).sum / window.count.to_f
      }
    end

    it "resolves a cross-row SMA via values" do
      prices[:sma] = sma
      _(prices.values(:sma)).must_equal [10.0, 15.0, 20.0]
    end

    it "resolves through coordinates" do
      prices[:sma] = sma
      _(prices.coordinates(:sma)).must_equal [10.0, 15.0, 20.0]
    end

    it "resolves through the no-arg to_h" do
      prices[:sma] = sma
      _(prices.to_h[:sma]).must_equal [10.0, 15.0, 20.0]
    end

    it "selects on the two-arity dimension" do
      prices[:sma] = sma
      _(prices[sma: ->(v){v > 12.0}].values(:date)).must_equal [2, 3]
    end

    it "resolves a two-arity dimension in a subset-method predicate" do
      prices[:sma] = sma
      result = prices.select{|row| row[:sma] > 12.0}
      _(result).must_be_kind_of Namo
      _(result.values(:date)).must_equal [2, 3]
    end

    it "resolves the two-arity formula on the no-arg first Row" do
      prices[:sma] = sma
      _(prices.first[:sma]).must_equal 10.0
    end

    it "resolves the two-arity formula on the no-arg last Row" do
      prices[:sma] = sma
      _(prices.last[:sma]).must_equal 20.0
    end

    it "windows over the yielding Namo — a filtered Namo computes over the filtered rows only" do
      prices[:sma] = sma
      filtered = prices.select{|row| row[:date] >= 2}
      # On the full Namo the date-2 SMA averages dates 1 and 2 (15.0); on the
      # filtered Namo it sees only date 2, so the value differs.
      _(prices.values(:sma)).must_equal [10.0, 15.0, 20.0]
      _(filtered.values(:sma)).must_equal [20.0, 25.0]
    end

    it "is live: appending a row changes the two-arity result on next access" do
      prices[:sma] = sma
      _(prices.last[:sma]).must_equal 20.0
      prices.data << {symbol: 'AAA', date: 4, close: 40.0}
      _(prices.last[:sma]).must_equal 25.0
    end

    it "carries a two-arity formula through a set-operator result, windowing over the combined rows" do
      a = Namo.new([{symbol: 'AAA', date: 1}, {symbol: 'AAA', date: 2}])
      b = Namo.new([{symbol: 'AAA', date: 3}])
      a[:peers] = ->(row, namo){namo.count}
      _((a + b).values(:peers)).must_equal [3, 3, 3]
    end

    it "carries a merged two-arity formula through a composition result, windowing over the joined rows" do
      left = Namo.new([{symbol: 'AAA', date: 1}, {symbol: 'AAA', date: 2}])
      right = Namo.new([{symbol: 'AAA', sector: 'tech'}])
      left[:peers] = ->(row, namo){namo.count}
      result = left * right
      _(result.values(:peers)).must_equal [2, 2]
    end

    it "resolves a two-arity formula of self inside a composition block" do
      left = Namo.new([{symbol: 'AAA', date: 1}, {symbol: 'AAA', date: 2}])
      right = Namo.new([{symbol: 'AAA', sector: 'tech'}])
      left[:peers] = ->(row, namo){namo.count}
      seen = nil
      left.*(right){|row, candidates| seen = row[:peers]; candidates}
      _(seen).must_equal 2
    end

    it "lets a one-arity formula reference a two-arity formula by name" do
      prices[:sma] = sma
      prices[:double_sma] = ->(row){row[:sma] * 2}
      _(prices.values(:double_sma)).must_equal [20.0, 30.0, 40.0]
    end

    it "lets a two-arity formula reference a one-arity formula by name" do
      prices[:tenth] = ->(row){row[:close] / 10.0}
      prices[:tenth_plus_count] = ->(row, namo){row[:tenth] + namo.count}
      _(prices.values(:tenth_plus_count)).must_equal [4.0, 5.0, 6.0]
    end

    it "returns [] for a two-arity dimension on an empty Namo without invoking the formula" do
      invoked = false
      empty = Namo.new([], formulae: {sma: ->(row, namo){invoked = true; 0}})
      _(empty.values(:sma)).must_equal []
      _(invoked).must_equal false
    end
  end

  describe "#[]= parameterised formulae" do
    let(:price_data) do
      [
        {symbol: 'AAA', date: 1, close: 10.0, volume: 100},
        {symbol: 'AAA', date: 2, close: 20.0, volume: 200},
        {symbol: 'AAA', date: 3, close: 30.0, volume: 300},
      ]
    end

    let(:prices) do
      Namo.new(price_data)
    end

    # A parameterised moving average: the field and the window length arrive at
    # access time, so one definition serves every column and every period.
    let(:sma) do
      proc do |row, namo, field, period|
        window = namo[symbol: row[:symbol], date: ->(d){d <= row[:date]}].last(period)
        window.sum{|r| r[field]} / window.count.to_f
      end
    end

    it "resolves with arguments through a yielded Row" do
      prices[:sma] = sma
      _(prices.first[:sma, :close, 2]).must_equal 10.0
      _(prices.last[:sma, :close, 2]).must_equal 25.0
    end

    it "serves different fields and periods from one definition" do
      prices[:sma] = sma
      _(prices.last[:sma, :close, 3]).must_equal 20.0
      _(prices.last[:sma, :volume, 2]).must_equal 250.0
    end

    it "resolves inside an Enumerable predicate" do
      prices[:sma] = sma
      result = prices.select{|row| row[:sma, :close, 2] > 12.0}
      _(result).must_be_kind_of Namo
      _(result.values(:date)).must_equal [2, 3]
    end

    it "lets a one-arity formula reference a parameterised formula with arguments" do
      prices[:sma] = sma
      prices[:rising] = proc{|row| row[:sma, :close, 1] > row[:sma, :close, 3]}
      _(prices.values(:rising)).must_equal [false, true, true]
    end

    it "lists a parameterised dimension in dimensions and derived_dimensions" do
      prices[:sma] = sma
      _(prices.dimensions).must_equal [:symbol, :date, :close, :volume, :sma]
      _(prices.derived_dimensions).must_equal [:sma]
    end

    it "omits a parameterised dimension from the no-arg values, coordinates, and to_h" do
      prices[:sma] = sma
      _(prices.values.keys).must_equal [:symbol, :date, :close, :volume]
      _(prices.coordinates.keys).must_equal [:symbol, :date, :close, :volume]
      _(prices.to_h.keys).must_equal [:symbol, :date, :close, :volume]
    end

    it "raises when values is asked for a parameterised dimension by name" do
      prices[:sma] = sma
      error = _(proc{prices.values(:sma)}).must_raise ArgumentError
      _(error.message).must_equal "wrong number of arguments for :sma (given 0, expected 2)"
    end

    it "raises when coordinates is asked for a parameterised dimension by name" do
      prices[:sma] = sma
      _(proc{prices.coordinates(:sma)}).must_raise ArgumentError
    end

    it "raises when a projection names a parameterised dimension" do
      prices[:sma] = sma
      _(proc{prices[:date, :sma]}).must_raise ArgumentError
    end

    it "raises when a selection selects on a parameterised dimension" do
      prices[:sma] = sma
      _(proc{prices[sma: ->(v){v > 12.0}]}).must_raise ArgumentError
    end

    it "carries a parameterised formula through contraction" do
      prices[:sma] = sma
      contracted = prices[-:volume]
      _(contracted.derived_dimensions).must_equal [:sma]
      _(contracted.first[:sma, :close, 2]).must_equal 10.0
    end

    it "carries a parameterised formula through selection, windowing over the filtered rows" do
      prices[:sma] = sma
      filtered = prices[date: 2..3]
      _(filtered.first[:sma, :close, 2]).must_equal 20.0
    end

    it "materialises through a one-arity wrapper that binds the arguments" do
      prices[:sma] = sma
      prices[:sma_close_2] = proc{|row| row[:sma, :close, 2]}
      _(prices.values(:sma_close_2)).must_equal [10.0, 15.0, 25.0]
      _(prices[:date, :sma_close_2].values(:sma_close_2)).must_equal [10.0, 15.0, 25.0]
    end

    it "includes a namo-plus-splat formula in the bulk views, called with no extra arguments" do
      prices[:flexible] = proc{|row, namo, *rest| rest.empty? ? namo.count : rest.sum}
      _(prices.values.keys).must_include :flexible
      _(prices.values(:flexible)).must_equal [3, 3, 3]
      _(prices.first[:flexible, 1, 2, 4]).must_equal 7
    end

    it "carries a parameterised formula through a set-operator result" do
      a = Namo.new(price_data.take(2))
      b = Namo.new([price_data.last])
      a[:sma] = sma
      _((a + b).last[:sma, :close, 2]).must_equal 25.0
    end

    it "returns [] for a parameterised dimension on an empty Namo without invoking the formula" do
      invoked = false
      empty = Namo.new([], formulae: {sma: ->(row, namo, field, period){invoked = true; 0}})
      _(empty.values(:sma)).must_equal []
      _(invoked).must_equal false
    end
  end

  describe "data/formula exclusivity" do
    context "projection" do
      let(:price_data) do
        [
          {symbol: 'AAA', date: 1, close: 10.0},
          {symbol: 'AAA', date: 2, close: 20.0},
          {symbol: 'AAA', date: 3, close: 30.0},
        ]
      end

      let(:prices) do
        Namo.new(price_data)
      end

      let(:sma) do
        ->(row, namo){
          window = namo[symbol: row[:symbol], date: ->(d){d <= row[:date]}]
          window.values(:close).sum / window.count.to_f
        }
      end

      it "agrees across all access paths on a materialised dimension" do
        prices[:sma] = sma
        projected = prices[:date, :sma]
        _(projected.values(:sma)).must_equal [10.0, 15.0, 20.0]
        _(projected.first[:sma]).must_equal projected.values(:sma).first
        _(projected[sma: ->(v){v > 12.0}].values(:date)).must_equal [2, 3]
      end

      it "lists a materialised dimension as data, not derived, exactly once" do
        prices[:sma] = sma
        projected = prices[:date, :sma]
        _(projected.data_dimensions).must_include :sma
        _(projected.derived_dimensions).wont_include :sma
        _(projected.dimensions.count(:sma)).must_equal 1
      end

      it "carries a dependent formula not named in the projection, resolving off the materialised column" do
        prices[:sma] = sma
        prices[:double_sma] = ->(row){row[:sma] * 2}
        projected = prices[:date, :sma]
        _(projected.derived_dimensions).must_equal [:double_sma]
        _(projected.values(:double_sma)).must_equal [20.0, 30.0, 40.0]
      end

      it "carries an omitted formula live, recomputing from the result's own rows" do
        sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
        projected = sales[:price, :quantity]
        _(projected.derived_dimensions).must_equal [:revenue]
        _(projected.values(:revenue)).must_equal [1000.0, 1500.0, 1000.0, 1500.0]
        projected.data.first[:quantity] = 200
        _(projected.values(:revenue).first).must_equal 2000.0
      end

      it "breaks on access when a carried formula's inputs were dropped (caveat emptor)" do
        sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
        projected = sales[:product]
        _(projected.derived_dimensions).must_equal [:revenue]
        _ { projected.values(:revenue) }.must_raise NoMethodError
      end

      it "materialises a two-arity formula windowed over the yielding Namo" do
        prices[:sma] = sma
        _(prices[:date, :sma].values(:sma)).must_equal [10.0, 15.0, 20.0]
      end

      it "windows a two-arity materialisation over a same-call selection" do
        prices[:sma] = sma
        projected = prices[:date, :sma, date: 2..3]
        _(projected.values(:sma)).must_equal [20.0, 25.0]
      end

      it "carries all formulae through a selection-only call" do
        sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
        result = sales[price: ..15.0]
        _(result.derived_dimensions).must_equal [:revenue]
        _(result.values(:revenue)).must_equal [1000.0, 1500.0]
      end

      it "carries all formulae through contraction" do
        sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
        result = sales[-:quarter]
        _(result.derived_dimensions).must_equal [:revenue]
        _(result.values(:revenue)).must_equal [1000.0, 1500.0, 1000.0, 1500.0]
      end

      it "returns pure materialised values and empty formulae when only derived names are projected" do
        prices[:sma] = sma
        projected = prices[:sma]
        _(projected.to_a).must_equal [{sma: 10.0}, {sma: 15.0}, {sma: 20.0}]
        _(projected.formulae).must_be_empty
      end

      it "returns an instance of self's class" do
        subclass = Class.new(Namo)
        namo = subclass.new([{x: 1}])
        namo[:double] = ->(row){row[:x] * 2}
        _(namo[:double].class).must_equal subclass
      end
    end

    context "composition" do
      let(:audited) do
        Namo.new([
          {symbol: 'BHP', margin: 0.3},
          {symbol: 'RIO', margin: 0.25}
        ])
      end

      let(:modelled) do
        namo = Namo.new([
          {symbol: 'BHP', price: 10.0, cost: 6.0},
          {symbol: 'RIO', price: 20.0, cost: 16.0}
        ])
        namo[:margin] = proc{|r| (r[:price] - r[:cost]) / r[:price]}
        namo
      end

      let(:audited_orders) do
        Namo.new([{order: 'A', margin: 0.3}])
      end

      let(:modelled_tiers) do
        namo = Namo.new([{tier: 'light', price: 10.0, cost: 6.0}])
        namo[:margin] = proc{|r| (r[:price] - r[:cost]) / r[:price]}
        namo
      end

      it "raises on * when self's data dimension is other's derived dimension" do
        _ { audited * modelled }.must_raise ArgumentError
      end

      it "raises on * when self's derived dimension is other's data dimension" do
        _ { modelled * audited }.must_raise ArgumentError
      end

      it "raises on ** when self's data dimension is other's derived dimension" do
        _ { audited_orders ** modelled_tiers }.must_raise ArgumentError
      end

      it "raises on ** when self's derived dimension is other's data dimension" do
        _ { modelled_tiers ** audited_orders }.must_raise ArgumentError
      end

      it "raises in the block forms of both operators" do
        _ { audited.*(modelled){|row, candidates| candidates} }.must_raise ArgumentError
        _ { audited_orders.**(modelled_tiers){|row, candidates| candidates} }.must_raise ArgumentError
      end

      it "names the colliding dimensions in the message" do
        err = _ { audited * modelled }.must_raise ArgumentError
        _(err.message).must_match(/name collision between data and formulae/)
        _(err.message).must_include ':margin'
      end

      it "does not raise on a formula-vs-formula collision — left wins" do
        left = Namo.new([{symbol: 'BHP', close: 42.5}])
        right = Namo.new([{symbol: 'BHP', pe: 14.5}])
        left[:margin] = proc{|r| :left}
        right[:margin] = proc{|r| :right}
        _((left * right).values(:margin)).must_equal [:left]
      end

      it "composes after explicit resolution by contraction" do
        result = audited[-:margin] * modelled
        _(result.values(:margin)).must_equal [0.4, 0.2]
      end
    end
  end

  describe "#each" do
    it "yields Row objects" do
      rows = []
      sales.each{|row| rows << row}
      _(rows.first).must_be_kind_of Namo::Row
      _(rows.length).must_equal 4
    end

    it "yields rows with access to data" do
      products = sales.map{|row| row[:product]}
      _(products).must_equal ['Widget', 'Widget', 'Gadget', 'Gadget']
    end

    it "yields rows with access to formulae" do
      sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
      revenues = sales.map{|row| row[:revenue]}
      _(revenues).must_equal [1000.0, 1500.0, 1000.0, 1500.0]
    end

    it "returns an enumerator without a block" do
      _(sales.each).must_be_kind_of Enumerator
    end
  end

  describe "Enumerable" do
    it "supports reduce" do
      total_quantity = sales.reduce(0){|sum, row| sum + row[:quantity]}
      _(total_quantity).must_equal 350
    end

    it "supports reduce with selection" do
      widget_quantity = sales[product: 'Widget'].reduce(0){|sum, row| sum + row[:quantity]}
      _(widget_quantity).must_equal 250
    end

    it "supports reduce with formulae" do
      sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
      total_revenue = sales.reduce(0){|sum, row| sum + row[:revenue]}
      _(total_revenue).must_equal 5000.0
    end

    it "supports reduce with selection and formulae" do
      sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
      widget_revenue = sales[product: 'Widget'].reduce(0){|sum, row| sum + row[:revenue]}
      _(widget_revenue).must_equal 2500.0
    end

    it "supports min_by" do
      cheapest = sales.min_by{|row| row[:price]}
      _(cheapest[:product]).must_equal 'Widget'
    end

    it "supports flat_map" do
      prices = sales.flat_map{|row| [row[:price]]}
      _(prices).must_equal [10.0, 10.0, 25.0, 25.0]
    end
  end

  describe "#select" do
    it "returns a Namo of matching rows" do
      result = sales.select{|row| row[:price] < 20.0}
      _(result).must_be_kind_of Namo
      _(result.to_a).must_equal [
        {product: 'Widget', quarter: 'Q1', price: 10.0, quantity: 100},
        {product: 'Widget', quarter: 'Q2', price: 10.0, quantity: 150}
      ]
    end

    it "selects using formula references in the block" do
      sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
      result = sales.select{|row| row[:revenue] >= 1500.0}
      _(result.to_a).must_equal [
        {product: 'Widget', quarter: 'Q2', price: 10.0, quantity: 150, revenue: 1500.0},
        {product: 'Gadget', quarter: 'Q2', price: 25.0, quantity: 60, revenue: 1500.0}
      ]
    end

    it "preserves formulae through to the returned Namo" do
      sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
      result = sales.select{|row| row[:price] < 20.0}
      _(result.values(:revenue)).must_equal [1000.0, 1500.0]
    end

    it "returns an empty Namo when nothing matches" do
      result = sales.select{|row| row[:price] > 1000.0}
      _(result).must_be_kind_of Namo
      _(result.to_a).must_equal []
    end

    it "returns an instance of self's class" do
      subclass = Class.new(Namo)
      result = subclass.new(sample_data).select{|row| row[:price] < 20.0}
      _(result.class).must_equal subclass
    end

    it "is aliased as filter, returning a Namo" do
      result = sales.filter{|row| row[:price] < 20.0}
      _(result).must_be_kind_of Namo
      _(result.values(:product)).must_equal ['Widget', 'Widget']
    end

    it "is aliased as find_all, returning a Namo" do
      result = sales.find_all{|row| row[:price] < 20.0}
      _(result).must_be_kind_of Namo
      _(result.values(:product)).must_equal ['Widget', 'Widget']
    end
  end

  describe "#reject" do
    it "returns the complement of select" do
      result = sales.reject{|row| row[:price] < 20.0}
      _(result).must_be_kind_of Namo
      _(result.to_a).must_equal [
        {product: 'Gadget', quarter: 'Q1', price: 25.0, quantity: 40},
        {product: 'Gadget', quarter: 'Q2', price: 25.0, quantity: 60}
      ]
    end

    it "together with select sums to the original" do
      selected = sales.select{|row| row[:price] < 20.0}
      rejected = sales.reject{|row| row[:price] < 20.0}
      _((selected.to_a + rejected.to_a).length).must_equal sample_data.length
    end

    it "preserves formulae through to the returned Namo" do
      sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
      result = sales.reject{|row| row[:price] < 20.0}
      _(result.values(:revenue)).must_equal [1000.0, 1500.0]
    end

    it "returns an instance of self's class" do
      subclass = Class.new(Namo)
      result = subclass.new(sample_data).reject{|row| row[:price] < 20.0}
      _(result.class).must_equal subclass
    end
  end

  describe "#sort_by" do
    it "returns rows in the specified order" do
      result = sales.sort_by{|row| row[:quantity]}
      _(result).must_be_kind_of Namo
      _(result.values(:quantity)).must_equal [40, 60, 100, 150]
    end

    it "sorts using formula references in the block" do
      sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
      result = sales.sort_by{|row| row[:revenue]}
      _(result.values(:revenue)).must_equal [1000.0, 1000.0, 1500.0, 1500.0]
    end

    it "returns an instance of self's class" do
      subclass = Class.new(Namo)
      result = subclass.new(sample_data).sort_by{|row| row[:quantity]}
      _(result.class).must_equal subclass
    end
  end

  describe "#first" do
    it "with an argument returns a Namo of the first n rows" do
      result = sales.first(2)
      _(result).must_be_kind_of Namo
      _(result.to_a).must_equal [
        {product: 'Widget', quarter: 'Q1', price: 10.0, quantity: 100},
        {product: 'Widget', quarter: 'Q2', price: 10.0, quantity: 150}
      ]
    end

    it "with an argument of 0 returns an empty Namo" do
      result = sales.first(0)
      _(result).must_be_kind_of Namo
      _(result.to_a).must_equal []
    end

    it "without an argument returns a Row" do
      result = sales.first
      _(result).must_be_kind_of Namo::Row
      _(result[:product]).must_equal 'Widget'
    end

    it "without an argument on an empty Namo returns nil" do
      _(Namo.new.first).must_be_nil
    end

    it "preserves formulae through to the returned Namo" do
      sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
      _(sales.first(2).values(:revenue)).must_equal [1000.0, 1500.0]
    end

    it "returns an instance of self's class with an argument" do
      subclass = Class.new(Namo)
      _(subclass.new(sample_data).first(2).class).must_equal subclass
    end
  end

  describe "#last" do
    it "with an argument returns a Namo of the last n rows" do
      result = sales.last(2)
      _(result).must_be_kind_of Namo
      _(result.to_a).must_equal [
        {product: 'Gadget', quarter: 'Q1', price: 25.0, quantity: 40},
        {product: 'Gadget', quarter: 'Q2', price: 25.0, quantity: 60}
      ]
    end

    it "with an argument of 0 returns an empty Namo" do
      result = sales.last(0)
      _(result).must_be_kind_of Namo
      _(result.to_a).must_equal []
    end

    it "without an argument returns a Row" do
      result = sales.last
      _(result).must_be_kind_of Namo::Row
      _(result[:product]).must_equal 'Gadget'
      _(result[:quarter]).must_equal 'Q2'
    end

    it "without an argument on an empty Namo returns nil" do
      _(Namo.new.last).must_be_nil
    end

    it "preserves formulae through to the returned Namo" do
      sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
      _(sales.last(2).values(:revenue)).must_equal [1000.0, 1500.0]
    end

    it "returns an instance of self's class with an argument" do
      subclass = Class.new(Namo)
      _(subclass.new(sample_data).last(2).class).must_equal subclass
    end
  end

  describe "#take" do
    it "returns a Namo of the first n rows" do
      result = sales.take(2)
      _(result).must_be_kind_of Namo
      _(result.values(:quantity)).must_equal [100, 150]
    end

    it "returns an empty Namo for n of 0" do
      _(sales.take(0).to_a).must_equal []
    end

    it "returns all rows when n exceeds the length" do
      _(sales.take(10).to_a).must_equal sample_data
    end

    it "returns an instance of self's class" do
      subclass = Class.new(Namo)
      _(subclass.new(sample_data).take(2).class).must_equal subclass
    end
  end

  describe "#drop" do
    it "returns a Namo of all rows past the first n" do
      result = sales.drop(2)
      _(result).must_be_kind_of Namo
      _(result.values(:quantity)).must_equal [40, 60]
    end

    it "returns all rows for n of 0" do
      _(sales.drop(0).to_a).must_equal sample_data
    end

    it "returns an empty Namo when n exceeds the length" do
      _(sales.drop(10).to_a).must_equal []
    end

    it "returns an instance of self's class" do
      subclass = Class.new(Namo)
      _(subclass.new(sample_data).drop(2).class).must_equal subclass
    end
  end

  describe "#take_while" do
    it "returns a Namo of leading rows while the predicate holds" do
      result = sales.take_while{|row| row[:price] < 20.0}
      _(result).must_be_kind_of Namo
      _(result.values(:product)).must_equal ['Widget', 'Widget']
    end

    it "evaluates the predicate against formula references" do
      sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
      result = sales.take_while{|row| row[:revenue] < 1500.0}
      _(result.values(:revenue)).must_equal [1000.0]
    end

    it "returns an instance of self's class" do
      subclass = Class.new(Namo)
      _(subclass.new(sample_data).take_while{|row| row[:price] < 20.0}.class).must_equal subclass
    end
  end

  describe "#drop_while" do
    it "returns a Namo of rows from the first predicate failure" do
      result = sales.drop_while{|row| row[:price] < 20.0}
      _(result).must_be_kind_of Namo
      _(result.values(:product)).must_equal ['Gadget', 'Gadget']
    end

    it "evaluates the predicate against formula references" do
      sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
      result = sales.drop_while{|row| row[:revenue] < 1500.0}
      _(result.values(:revenue)).must_equal [1500.0, 1000.0, 1500.0]
    end

    it "returns an instance of self's class" do
      subclass = Class.new(Namo)
      _(subclass.new(sample_data).drop_while{|row| row[:price] < 20.0}.class).must_equal subclass
    end
  end

  describe "#uniq" do
    let(:dup_data) do
      [
        {product: 'Widget', quarter: 'Q1'},
        {product: 'Widget', quarter: 'Q1'},
        {product: 'Gadget', quarter: 'Q1'},
        {product: 'Widget', quarter: 'Q2'}
      ]
    end

    it "without a block dedupes rows on full-row equality" do
      result = Namo.new(dup_data).uniq
      _(result).must_be_kind_of Namo
      _(result.to_a).must_equal [
        {product: 'Widget', quarter: 'Q1'},
        {product: 'Gadget', quarter: 'Q1'},
        {product: 'Widget', quarter: 'Q2'}
      ]
    end

    it "distinguishes numeric types, matching Row#eql? semantics" do
      result = Namo.new([{n: 1}, {n: 1.0}]).uniq
      _(result.to_a).must_equal [{n: 1}, {n: 1.0}]
    end

    it "with a block dedupes on the block's return value" do
      result = Namo.new(dup_data).uniq{|row| row[:product]}
      _(result.to_a).must_equal [
        {product: 'Widget', quarter: 'Q1'},
        {product: 'Gadget', quarter: 'Q1'}
      ]
    end

    it "preserves formulae through to the returned Namo" do
      namo = Namo.new(dup_data)
      namo[:label] = proc{|r| "#{r[:product]}-#{r[:quarter]}"}
      result = namo.uniq
      _(result.values(:label)).must_equal ['Widget-Q1', 'Gadget-Q1', 'Widget-Q2']
    end

    it "returns an instance of self's class" do
      subclass = Class.new(Namo)
      _(subclass.new(dup_data).uniq.class).must_equal subclass
    end
  end

  describe "#partition" do
    it "returns a two-element Array of Namos" do
      result = sales.partition{|row| row[:price] < 20.0}
      _(result).must_be_kind_of Array
      _(result.length).must_equal 2
      _(result[0]).must_be_kind_of Namo
      _(result[1]).must_be_kind_of Namo
    end

    it "splits into matches and non-matches summing to the original" do
      matches, non_matches = sales.partition{|row| row[:price] < 20.0}
      _(matches.to_a).must_equal [
        {product: 'Widget', quarter: 'Q1', price: 10.0, quantity: 100},
        {product: 'Widget', quarter: 'Q2', price: 10.0, quantity: 150}
      ]
      _(non_matches.to_a).must_equal [
        {product: 'Gadget', quarter: 'Q1', price: 25.0, quantity: 40},
        {product: 'Gadget', quarter: 'Q2', price: 25.0, quantity: 60}
      ]
      _((matches.to_a + non_matches.to_a).length).must_equal sample_data.length
    end

    it "partitions using formula references in the block" do
      sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
      matches, non_matches = sales.partition{|row| row[:revenue] >= 1500.0}
      _(matches.values(:revenue)).must_equal [1500.0, 1500.0]
      _(non_matches.values(:revenue)).must_equal [1000.0, 1000.0]
    end

    it "preserves formulae through to both returned Namos" do
      sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
      matches, non_matches = sales.partition{|row| row[:price] < 20.0}
      _(matches.values(:revenue)).must_equal [1000.0, 1500.0]
      _(non_matches.values(:revenue)).must_equal [1000.0, 1500.0]
    end

    it "returns instances of self's class" do
      subclass = Class.new(Namo)
      matches, non_matches = subclass.new(sample_data).partition{|row| row[:price] < 20.0}
      _(matches.class).must_equal subclass
      _(non_matches.class).must_equal subclass
    end
  end

  describe "subset methods on an empty Namo" do
    let(:empty) { Namo.new }

    it "select returns an empty Namo" do
      _(empty.select{|row| true}.to_a).must_equal []
    end

    it "reject returns an empty Namo" do
      _(empty.reject{|row| true}.to_a).must_equal []
    end

    it "sort_by returns an empty Namo" do
      _(empty.sort_by{|row| row[:x]}.to_a).must_equal []
    end

    it "first(n) returns an empty Namo" do
      _(empty.first(2).to_a).must_equal []
    end

    it "last(n) returns an empty Namo" do
      _(empty.last(2).to_a).must_equal []
    end

    it "take and drop return empty Namos" do
      _(empty.take(2).to_a).must_equal []
      _(empty.drop(2).to_a).must_equal []
    end

    it "take_while and drop_while return empty Namos" do
      _(empty.take_while{|row| true}.to_a).must_equal []
      _(empty.drop_while{|row| true}.to_a).must_equal []
    end

    it "uniq returns an empty Namo" do
      _(empty.uniq.to_a).must_equal []
    end

    it "partition returns two empty Namos" do
      matches, non_matches = empty.partition{|row| true}
      _(matches.to_a).must_equal []
      _(non_matches.to_a).must_equal []
    end
  end

  describe "unchanged Enumerable methods" do
    it "map still returns an Array" do
      _(sales.map{|row| row[:product]}).must_be_kind_of Array
    end

    it "flat_map still returns an Array" do
      _(sales.flat_map{|row| [row[:price]]}).must_be_kind_of Array
    end

    it "reduce still returns a scalar" do
      _(sales.reduce(0){|sum, row| sum + row[:quantity]}).must_equal 350
    end
  end

  describe "Namo::Enumerable module" do
    it "is a Module supplying the subset methods" do
      _(Namo::Enumerable).must_be_kind_of Module
    end

    it "is included in Namo, transitively including stdlib Enumerable" do
      _(Namo.include?(Namo::Enumerable)).must_equal true
      _(Namo.include?(Enumerable)).must_equal true
    end

    it "sits above stdlib Enumerable so its overrides win" do
      ancestors = Namo.ancestors
      _(ancestors.index(Namo::Enumerable) < ancestors.index(::Enumerable)).must_equal true
    end
  end

  describe "#+" do
    let(:more_data) do
      [
        {product: 'Widget', quarter: 'Q3', price: 10.0, quantity: 200},
        {product: 'Gadget', quarter: 'Q3', price: 25.0, quantity: 80}
      ]
    end

    let(:more_sales) do
      Namo.new(more_data)
    end

    it "concatenates rows" do
      result = sales + more_sales
      _(result.to_a.count).must_equal 6
      _(result.to_a).must_equal(sample_data + more_data)
    end

    it "preserves dimensions" do
      result = sales + more_sales
      _(result.dimensions).must_equal [:product, :quarter, :price, :quantity]
    end

    it "carries formulae through from self" do
      sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
      result = sales + more_sales
      _(result.map{|row| row[:revenue]}).must_equal [1000.0, 1500.0, 1000.0, 1500.0, 2000.0, 2000.0]
    end

    it "merges formulae from other" do
      more_sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
      result = sales + more_sales
      _(result.map{|row| row[:revenue]}).must_equal [1000.0, 1500.0, 1000.0, 1500.0, 2000.0, 2000.0]
    end

    it "prefers self's formulae on conflict" do
      sales[:label] = proc{|r| "self: #{r[:product]}"}
      more_sales[:label] = proc{|r| "other: #{r[:product]}"}
      result = sales + more_sales
      _(result.map{|row| row[:label]}).must_equal [
        'self: Widget', 'self: Widget', 'self: Gadget', 'self: Gadget',
        'self: Widget', 'self: Gadget'
      ]
    end

    it "raises when dimensions differ" do
      other = Namo.new([{product: 'Widget', quarter: 'Q1'}])
      _ { sales + other }.must_raise ArgumentError
    end
  end

  describe "#-" do
    let(:to_remove) do
      Namo.new([
        {product: 'Widget', quarter: 'Q1', price: 10.0, quantity: 100},
        {product: 'Gadget', quarter: 'Q2', price: 25.0, quantity: 60}
      ])
    end

    it "removes matching rows" do
      result = sales - to_remove
      _(result.to_a.count).must_equal 2
      _(result.to_a).must_equal [
        {product: 'Widget', quarter: 'Q2', price: 10.0, quantity: 150},
        {product: 'Gadget', quarter: 'Q1', price: 25.0, quantity: 40}
      ]
    end

    it "preserves non-matching rows" do
      other = Namo.new([{product: 'Thingo', quarter: 'Q4', price: 99.0, quantity: 1}])
      result = sales - other
      _(result.to_a).must_equal sample_data
    end

    it "carries formulae through from self" do
      sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
      result = sales - to_remove
      _(result.map{|row| row[:revenue]}).must_equal [1500.0, 1000.0]
    end

    it "raises when dimensions differ" do
      other = Namo.new([{product: 'Widget', quarter: 'Q1'}])
      _ { sales - other }.must_raise ArgumentError
    end
  end

  describe "#&" do
    let(:other) do
      Namo.new([
        {product: 'Widget', quarter: 'Q1', price: 10.0, quantity: 100},
        {product: 'Gadget', quarter: 'Q2', price: 25.0, quantity: 60},
        {product: 'Thingo', quarter: 'Q3', price: 5.0, quantity: 10}
      ])
    end

    it "returns rows present in both" do
      result = sales & other
      _(result.to_a).must_equal [
        {product: 'Widget', quarter: 'Q1', price: 10.0, quantity: 100},
        {product: 'Gadget', quarter: 'Q2', price: 25.0, quantity: 60}
      ]
    end

    it "returns empty when nothing overlaps" do
      other = Namo.new([{product: 'Thingo', quarter: 'Q3', price: 5.0, quantity: 10}])
      result = sales & other
      _(result.to_a).must_equal []
    end

    it "preserves dimensions" do
      result = sales & other
      _(result.dimensions).must_equal [:product, :quarter, :price, :quantity]
    end

    it "carries formulae through from self" do
      sales[:revenue] = proc{|r| r[:price] * r[:quantity]}
      result = sales & other
      _(result.map{|row| row[:revenue]}).must_equal [1000.0, 1500.0]
    end

    it "raises when dimensions differ" do
      other = Namo.new([{product: 'Widget', quarter: 'Q1'}])
      _ { sales & other }.must_raise ArgumentError
    end
  end

  describe "#|" do
    let(:other) do
      Namo.new([
        {product: 'Widget', quarter: 'Q1', price: 10.0, quantity: 100},
        {product: 'Thingo', quarter: 'Q3', price: 5.0, quantity: 10}
      ])
    end

    it "returns all rows deduplicated" do
      result = sales | other
      _(result.to_a).must_equal [
        {product: 'Widget', quarter: 'Q1', price: 10.0, quantity: 100},
        {product: 'Widget', quarter: 'Q2', price: 10.0, quantity: 150},
        {product: 'Gadget', quarter: 'Q1', price: 25.0, quantity: 40},
        {product: 'Gadget', quarter: 'Q2', price: 25.0, quantity: 60},
        {product: 'Thingo', quarter: 'Q3', price: 5.0, quantity: 10}
      ]
    end

    it "preserves dimensions" do
      result = sales | other
      _(result.dimensions).must_equal [:product, :quarter, :price, :quantity]
    end

    it "merges formulae from other" do
      other[:revenue] = proc{|r| r[:price] * r[:quantity]}
      result = sales | other
      _(result.map{|row| row[:revenue]}).must_equal [1000.0, 1500.0, 1000.0, 1500.0, 50.0]
    end

    it "prefers self's formulae on conflict" do
      sales[:label] = proc{|r| "self: #{r[:product]}"}
      other[:label] = proc{|r| "other: #{r[:product]}"}
      result = sales | other
      _(result.map{|row| row[:label]}).must_equal [
        'self: Widget', 'self: Widget', 'self: Gadget', 'self: Gadget', 'self: Thingo'
      ]
    end

    it "raises when dimensions differ" do
      other = Namo.new([{product: 'Widget', quarter: 'Q1'}])
      _ { sales | other }.must_raise ArgumentError
    end
  end

  describe "#^" do
    let(:other) do
      Namo.new([
        {product: 'Widget', quarter: 'Q1', price: 10.0, quantity: 100},
        {product: 'Gadget', quarter: 'Q2', price: 25.0, quantity: 60},
        {product: 'Thingo', quarter: 'Q3', price: 5.0, quantity: 10}
      ])
    end

    it "returns rows in one but not both" do
      result = sales ^ other
      _(result.to_a).must_equal [
        {product: 'Widget', quarter: 'Q2', price: 10.0, quantity: 150},
        {product: 'Gadget', quarter: 'Q1', price: 25.0, quantity: 40},
        {product: 'Thingo', quarter: 'Q3', price: 5.0, quantity: 10}
      ]
    end

    it "returns empty when both are identical" do
      result = sales ^ sales
      _(result.to_a).must_equal []
    end

    it "returns all rows when nothing overlaps" do
      other = Namo.new([{product: 'Thingo', quarter: 'Q3', price: 5.0, quantity: 10}])
      result = sales ^ other
      _(result.to_a.count).must_equal 5
    end

    it "merges formulae with self winning on conflict" do
      sales[:label] = proc{|r| "self: #{r[:product]}"}
      other[:label] = proc{|r| "other: #{r[:product]}"}
      result = sales ^ other
      _(result.map{|row| row[:label]}).must_equal [
        'self: Widget', 'self: Gadget', 'self: Thingo'
      ]
    end

    it "raises when dimensions differ" do
      other = Namo.new([{product: 'Widget', quarter: 'Q1'}])
      _ { sales ^ other }.must_raise ArgumentError
    end
  end

  describe "#*" do
    let(:ohlcv) do
      Namo.new([
        {symbol: 'BHP', date: '2025-01-01', close: 42.5},
        {symbol: 'RIO', date: '2025-01-01', close: 118.3}
      ])
    end

    let(:fundamentals) do
      Namo.new([
        {symbol: 'BHP', pe: 14.5},
        {symbol: 'RIO', pe: 9.2}
      ])
    end

    it "joins on a single shared dimension" do
      result = ohlcv * fundamentals
      _(result.to_a).must_equal [
        {symbol: 'BHP', date: '2025-01-01', close: 42.5, pe: 14.5},
        {symbol: 'RIO', date: '2025-01-01', close: 118.3, pe: 9.2}
      ]
    end

    it "joins on multiple shared dimensions" do
      a = Namo.new([
        {symbol: 'BHP', date: '2025-01-01', close: 42.5},
        {symbol: 'BHP', date: '2025-01-02', close: 43.0}
      ])
      b = Namo.new([
        {symbol: 'BHP', date: '2025-01-01', volume: 1000},
        {symbol: 'BHP', date: '2025-01-02', volume: 1500}
      ])
      result = a * b
      _(result.to_a).must_equal [
        {symbol: 'BHP', date: '2025-01-01', close: 42.5, volume: 1000},
        {symbol: 'BHP', date: '2025-01-02', close: 43.0, volume: 1500}
      ]
    end

    it "preserves non-shared dimensions from both sides" do
      result = ohlcv * fundamentals
      _(result.dimensions).must_equal [:symbol, :date, :close, :pe]
    end

    it "drops unmatched rows from both sides (inner-join symmetry)" do
      left = Namo.new([
        {symbol: 'BHP', close: 42.5},
        {symbol: 'CBA', close: 100.0}
      ])
      right = Namo.new([
        {symbol: 'BHP', pe: 14.5},
        {symbol: 'RIO', pe: 9.2}
      ])
      result = left * right
      _(result.to_a).must_equal [{symbol: 'BHP', close: 42.5, pe: 14.5}]
    end

    it "produces multiplicative duplicates when inputs have duplicates on shared dimensions" do
      left = Namo.new([
        {symbol: 'BHP', close: 42.5},
        {symbol: 'BHP', close: 43.0}
      ])
      right = Namo.new([
        {symbol: 'BHP', pe: 14.5},
        {symbol: 'BHP', pe: 14.7}
      ])
      result = left * right
      _(result.to_a.length).must_equal 4
      _(result.to_a).must_equal [
        {symbol: 'BHP', close: 42.5, pe: 14.5},
        {symbol: 'BHP', close: 42.5, pe: 14.7},
        {symbol: 'BHP', close: 43.0, pe: 14.5},
        {symbol: 'BHP', close: 43.0, pe: 14.7}
      ]
    end

    it "carries formulae through from self" do
      ohlcv[:label] = proc{|r| "#{r[:symbol]}-self"}
      result = ohlcv * fundamentals
      _(result.map{|row| row[:label]}).must_equal ['BHP-self', 'RIO-self']
    end

    it "merges formulae from other" do
      fundamentals[:flag] = proc{|r| "pe=#{r[:pe]}"}
      result = ohlcv * fundamentals
      _(result.map{|row| row[:flag]}).must_equal ['pe=14.5', 'pe=9.2']
    end

    it "prefers self's formulae on conflict" do
      ohlcv[:label] = proc{|r| "self: #{r[:symbol]}"}
      fundamentals[:label] = proc{|r| "other: #{r[:symbol]}"}
      result = ohlcv * fundamentals
      _(result.map{|row| row[:label]}).must_equal ['self: BHP', 'self: RIO']
    end

    it "raises ArgumentError when there are no shared dimensions" do
      a = Namo.new([{symbol: 'BHP'}])
      b = Namo.new([{quarter: 'Q1'}])
      err = _ { a * b }.must_raise ArgumentError
      _(err.message).must_match(/no shared dimensions, need to have shared dimensions/)
    end

    it "raises TypeError on a non-Namo operand" do
      _ { ohlcv * [{symbol: 'BHP'}] }.must_raise TypeError
    end

    it "returns an instance of self's class" do
      subclass = Class.new(Namo)
      a = subclass.new([{symbol: 'BHP', close: 42.5}])
      b = Namo.new([{symbol: 'BHP', pe: 14.5}])
      _((a * b).class).must_equal subclass
    end

    context "with a block" do
      let(:prices) do
        Namo.new([
          {symbol: 'BHP', date: '2025-02-15', close: 42.5},
          {symbol: 'BHP', date: '2025-05-20', close: 44.0}
        ])
      end

      let(:quarterly) do
        Namo.new([
          {symbol: 'BHP', quarter_end: '2024-12-31', eps: 1.0},
          {symbol: 'BHP', quarter_end: '2025-03-31', eps: 1.2}
        ])
      end

      let(:most_recent_quarter) do
        proc do |row, candidates|
          candidates[quarter_end: ->(qe){qe <= row[:date]}].sort_by{|f| f[:quarter_end]}.last(1)
        end
      end

      it "pairs each left row with the single match the block returns" do
        result = prices.*(quarterly, &most_recent_quarter)
        _(result.to_a).must_equal [
          {symbol: 'BHP', date: '2025-02-15', close: 42.5, quarter_end: '2024-12-31', eps: 1.0},
          {symbol: 'BHP', date: '2025-05-20', close: 44.0, quarter_end: '2025-03-31', eps: 1.2}
        ]
      end

      it "drops a left row whose block returns an empty Namo" do
        early = Namo.new([
          {symbol: 'BHP', date: '2024-06-01', close: 40.0},
          {symbol: 'BHP', date: '2025-05-20', close: 44.0}
        ])
        result = early.*(quarterly, &most_recent_quarter)
        _(result.to_a).must_equal [
          {symbol: 'BHP', date: '2025-05-20', close: 44.0, quarter_end: '2025-03-31', eps: 1.2}
        ]
      end

      it "pairs each row when the block returns a multi-row Namo (selector, not reducer)" do
        left = Namo.new([{symbol: 'BHP', date: '2025-05-20', close: 44.0}])
        result = left.*(quarterly){|row, candidates| candidates}
        _(result.to_a).must_equal [
          {symbol: 'BHP', date: '2025-05-20', close: 44.0, quarter_end: '2024-12-31', eps: 1.0},
          {symbol: 'BHP', date: '2025-05-20', close: 44.0, quarter_end: '2025-03-31', eps: 1.2}
        ]
      end

      it "selects on a derived dimension of other inside the block" do
        prices = Namo.new([
          {symbol: 'BHP', close: 42.5},
          {symbol: 'RIO', close: 118.3}
        ])
        funds = Namo.new([
          {symbol: 'BHP', price: 42.5, eps: 3.0},
          {symbol: 'RIO', price: 118.3, eps: 13.0}
        ])
        funds[:pe] = proc{|f| f[:price] / f[:eps]}
        result = prices.*(funds){|row, candidates| candidates[pe: ->(v){v && v < 10}]}
        _(result.values(:symbol)).must_equal ['RIO']
        _(result.values(:close)).must_equal [118.3]
      end

      it "resolves a derived dimension of self referenced in the block" do
        dated = Namo.new([{symbol: 'BHP', date: '2025-05-20', close: 44.0}])
        dated[:cutoff] = proc{|r| r[:date]}
        result = dated.*(quarterly){|row, candidates| candidates[quarter_end: ->(qe){qe <= row[:cutoff]}].sort_by{|f| f[:quarter_end]}.last(1)}
        _(result.to_a).must_equal [
          {symbol: 'BHP', date: '2025-05-20', close: 44.0, quarter_end: '2025-03-31', eps: 1.2, cutoff: '2025-05-20'}
        ]
      end

      it "produces the same result formulae as the no-block form" do
        ohlcv = Namo.new([
          {symbol: 'BHP', close: 42.5},
          {symbol: 'RIO', close: 118.3}
        ])
        fundamentals = Namo.new([
          {symbol: 'BHP', pe: 14.5},
          {symbol: 'RIO', pe: 9.2}
        ])
        ohlcv[:label] = proc{|r| "#{r[:symbol]}-self"}
        fundamentals[:flag] = proc{|r| "pe=#{r[:pe]}"}
        blocked = ohlcv.*(fundamentals){|row, candidates| candidates}
        plain = ohlcv * fundamentals
        _(blocked.derived_dimensions).must_equal plain.derived_dimensions
        _(blocked.values(:label)).must_equal plain.values(:label)
        _(blocked.values(:flag)).must_equal plain.values(:flag)
      end

      it "leaves other's derived dimension unstored but resolvable on the result" do
        prices = Namo.new([{symbol: 'BHP', close: 42.5}])
        funds = Namo.new([{symbol: 'BHP', price: 42.5, eps: 3.0}])
        funds[:pe] = proc{|f| f[:price] / f[:eps]}
        result = prices.*(funds){|row, candidates| candidates}
        _(result.data_dimensions).wont_include :pe
        _(result.derived_dimensions).must_include :pe
        _(result.values(:pe)).must_equal [42.5 / 3.0]
      end

      it "returns an instance of self's class" do
        subclass = Class.new(Namo)
        a = subclass.new([{symbol: 'BHP', close: 42.5}])
        b = Namo.new([{symbol: 'BHP', pe: 14.5}])
        result = a.*(b){|row, candidates| candidates}
        _(result.class).must_equal subclass
      end

      it "still raises ArgumentError on no shared dimensions" do
        a = Namo.new([{symbol: 'BHP'}])
        b = Namo.new([{quarter: 'Q1'}])
        _ { a.*(b){|row, candidates| candidates} }.must_raise ArgumentError
      end

      it "still raises TypeError on a non-Namo operand" do
        _ { ohlcv.*([{symbol: 'BHP'}]){|row, candidates| candidates} }.must_raise TypeError
      end
    end
  end

  describe "#**" do
    let(:products) do
      Namo.new([{product: 'Widget'}, {product: 'Gadget'}])
    end

    let(:quarters) do
      Namo.new([{quarter: 'Q1'}, {quarter: 'Q2'}])
    end

    it "Cartesian-products two disjoint Namos" do
      result = products ** quarters
      _(result.to_a).must_equal [
        {product: 'Widget', quarter: 'Q1'},
        {product: 'Widget', quarter: 'Q2'},
        {product: 'Gadget', quarter: 'Q1'},
        {product: 'Gadget', quarter: 'Q2'}
      ]
    end

    it "has self.data.length * other.data.length rows" do
      a = Namo.new([{x: 1}, {x: 2}, {x: 3}])
      b = Namo.new([{y: 'a'}, {y: 'b'}])
      _((a ** b).to_a.length).must_equal 6
    end

    it "output dimensions are self.data_dimensions + other.data_dimensions" do
      result = products ** quarters
      _(result.dimensions).must_equal [:product, :quarter]
    end

    it "preserves duplicates on either side multiplicatively" do
      a = Namo.new([{x: 1}, {x: 1}])
      b = Namo.new([{y: 'a'}, {y: 'a'}])
      result = a ** b
      _(result.to_a.length).must_equal 4
    end

    it "carries formulae through from self" do
      products[:label] = proc{|r| "self: #{r[:product]}"}
      result = products ** quarters
      _(result.map{|row| row[:label]}).must_equal [
        'self: Widget', 'self: Widget', 'self: Gadget', 'self: Gadget'
      ]
    end

    it "merges formulae from other" do
      quarters[:flag] = proc{|r| "q=#{r[:quarter]}"}
      result = products ** quarters
      _(result.map{|row| row[:flag]}).must_equal ['q=Q1', 'q=Q2', 'q=Q1', 'q=Q2']
    end

    it "prefers self's formulae on conflict" do
      products[:label] = proc{|r| "self: #{r[:product]}"}
      quarters[:label] = proc{|r| "other: #{r[:quarter]}"}
      result = products ** quarters
      _(result.map{|row| row[:label]}).must_equal [
        'self: Widget', 'self: Widget', 'self: Gadget', 'self: Gadget'
      ]
    end

    it "raises ArgumentError when any dimension is shared" do
      a = Namo.new([{symbol: 'BHP', close: 42.5}])
      b = Namo.new([{symbol: 'RIO', pe: 14.5}])
      err = _ { a ** b }.must_raise ArgumentError
      _(err.message).must_match(/dimensions in common, need no common dimensions/)
    end

    it "raises TypeError on a non-Namo operand" do
      _ { products ** [{quarter: 'Q1'}] }.must_raise TypeError
    end

    it "returns an instance of self's class" do
      subclass = Class.new(Namo)
      a = subclass.new([{product: 'Widget'}])
      b = Namo.new([{quarter: 'Q1'}])
      _((a ** b).class).must_equal subclass
    end

    context "with a block" do
      let(:orders) do
        Namo.new([
          {order: 'A', weight: 5},
          {order: 'B', weight: 15}
        ])
      end

      let(:tiers) do
        Namo.new([
          {tier: 'light', max_weight: 10},
          {tier: 'heavy', max_weight: 20}
        ])
      end

      it "filters pairings by the selector block (one-to-many)" do
        result = orders.**(tiers){|row, candidates| candidates[max_weight: ->(w){w >= row[:weight]}]}
        _(result.to_a).must_equal [
          {order: 'A', weight: 5, tier: 'light', max_weight: 10},
          {order: 'A', weight: 5, tier: 'heavy', max_weight: 20},
          {order: 'B', weight: 15, tier: 'heavy', max_weight: 20}
        ]
      end

      it "drops a left row whose block returns an empty Namo" do
        with_unservable = Namo.new([
          {order: 'C', weight: 50},
          {order: 'A', weight: 5}
        ])
        result = with_unservable.**(tiers){|row, candidates| candidates[max_weight: ->(w){w >= row[:weight]}]}
        _(result.to_a).must_equal [
          {order: 'A', weight: 5, tier: 'light', max_weight: 10},
          {order: 'A', weight: 5, tier: 'heavy', max_weight: 20}
        ]
      end

      it "reproduces the no-block product when the block returns all candidates" do
        blocked = products.**(quarters){|row, candidates| candidates}
        plain = products ** quarters
        _(blocked.to_a).must_equal plain.to_a
      end

      it "selects on a derived dimension of other inside the block" do
        weighted_tiers = Namo.new([
          {tier: 'light', max_weight: 10},
          {tier: 'heavy', max_weight: 20}
        ])
        weighted_tiers[:premium] = proc{|t| t[:max_weight] > 15}
        result = orders.**(weighted_tiers){|row, candidates| candidates[premium: ->(v){v}]}
        _(result.to_a).must_equal [
          {order: 'A', weight: 5, tier: 'heavy', max_weight: 20, premium: true},
          {order: 'B', weight: 15, tier: 'heavy', max_weight: 20, premium: true}
        ]
      end

      it "produces the same result formulae as the no-block form" do
        products[:plabel] = proc{|r| "p=#{r[:product]}"}
        quarters[:qlabel] = proc{|r| "q=#{r[:quarter]}"}
        blocked = products.**(quarters){|row, candidates| candidates}
        plain = products ** quarters
        _(blocked.derived_dimensions).must_equal plain.derived_dimensions
        _(blocked.values(:plabel)).must_equal plain.values(:plabel)
        _(blocked.values(:qlabel)).must_equal plain.values(:qlabel)
      end

      it "returns an instance of self's class" do
        subclass = Class.new(Namo)
        a = subclass.new([{product: 'Widget'}])
        b = Namo.new([{quarter: 'Q1'}])
        result = a.**(b){|row, candidates| candidates}
        _(result.class).must_equal subclass
      end

      it "still raises ArgumentError when a dimension is shared" do
        a = Namo.new([{symbol: 'BHP', close: 42.5}])
        b = Namo.new([{symbol: 'RIO', pe: 14.5}])
        _ { a.**(b){|row, candidates| candidates} }.must_raise ArgumentError
      end

      it "still raises TypeError on a non-Namo operand" do
        _ { products.**([{quarter: 'Q1'}]){|row, candidates| candidates} }.must_raise TypeError
      end
    end
  end

  describe "#/" do
    let(:combined) do
      Namo.new([
        {symbol: 'BHP', date: '2025-01-01', close: 42.5, pe: 14.5},
        {symbol: 'RIO', date: '2025-01-01', close: 118.3, pe: 9.2}
      ])
    end

    let(:fundamentals) do
      Namo.new([
        {symbol: 'BHP', pe: 14.5},
        {symbol: 'RIO', pe: 9.2}
      ])
    end

    it "removes dimensions present in both self and other (the intersection)" do
      result = combined / fundamentals
      _(result.dimensions).must_equal [:date, :close]
    end

    it "preserves dimensions exclusive to self" do
      result = combined / fundamentals
      _(result.to_a).must_equal [
        {date: '2025-01-01', close: 42.5},
        {date: '2025-01-01', close: 118.3}
      ]
    end

    it "dedupes rows that collide after projection" do
      a = Namo.new([
        {symbol: 'BHP', close: 42.5},
        {symbol: 'RIO', close: 42.5}
      ])
      b = Namo.new([{symbol: 'X'}])
      result = a / b
      _(result.to_a).must_equal [{close: 42.5}]
    end

    it "carries formulae through from self" do
      combined[:label] = proc{|r| "row: #{r[:close]}"}
      result = combined / fundamentals
      _(result.map{|row| row[:label]}).must_equal ['row: 42.5', 'row: 118.3']
    end

    it "is a no-op when self and other share no dimensions" do
      shipments = Namo.new([{order_id: 1, weight: 10}])
      weather = Namo.new([{date: '2025-01-01', temperature: 22}])
      _(shipments / weather).must_equal shipments
    end

    it "ignores dimensions present in other but not in self" do
      a = Namo.new([{symbol: 'BHP', close: 42.5}])
      b = Namo.new([{symbol: 'BHP', pe: 14.5, sector: 'Mining'}])
      result = a / b
      _(result.dimensions).must_equal [:close]
    end

    it "is idempotent" do
      first = combined / fundamentals
      second = first / fundamentals
      _(second).must_equal first
    end

    it "raises TypeError on a non-Namo operand" do
      _ { combined / [{symbol: 'BHP'}] }.must_raise TypeError
    end

    it "returns an instance of self's class" do
      subclass = Class.new(Namo)
      a = subclass.new([{symbol: 'BHP', close: 42.5}])
      b = Namo.new([{symbol: 'BHP', pe: 14.5}])
      _((a / b).class).must_equal subclass
    end
  end

  describe "composition round-trip" do
    it "satisfies (a ** b) / b == a for disjoint a and b" do
      a = Namo.new([{symbol: 'BHP'}, {symbol: 'RIO'}])
      b = Namo.new([{quarter: 'Q1'}, {quarter: 'Q2'}])
      _((a ** b) / b).must_equal a
    end

    it "satisfies (a * b) / b == a[-:shared] for a and b with shared dimensions (shared dimensions lost)" do
      a = Namo.new([{symbol: 'BHP', close: 42.5}, {symbol: 'RIO', close: 118.3}])
      b = Namo.new([{symbol: 'BHP', pe: 14.5}, {symbol: 'RIO', pe: 9.2}])
      _((a * b) / b).must_equal Namo.new([{close: 42.5}, {close: 118.3}])
    end
  end

  describe "#==" do
    it "is true for same data, same order" do
      a = Namo.new([{x: 1}, {x: 2}])
      b = Namo.new([{x: 1}, {x: 2}])
      _(a == b).must_equal true
    end

    it "is true for same data, different order" do
      a = Namo.new([{x: 1}, {x: 2}])
      b = Namo.new([{x: 2}, {x: 1}])
      _(a == b).must_equal true
    end

    it "is false for different data" do
      a = Namo.new([{x: 1}, {x: 2}])
      b = Namo.new([{x: 1}, {x: 3}])
      _(a == b).must_equal false
    end

    it "is multiset-aware: duplicates count" do
      a = Namo.new([{x: 1}])
      b = Namo.new([{x: 1}, {x: 1}])
      _(a == b).must_equal false
    end

    it "is true across subclasses with same data" do
      subclass = Class.new(Namo)
      a = Namo.new([{x: 1}, {x: 2}])
      b = subclass.new([{x: 1}, {x: 2}])
      _(a == b).must_equal true
    end

    it "ignores formulae" do
      a = Namo.new([{x: 1}, {x: 2}])
      b = Namo.new([{x: 1}, {x: 2}])
      b[:y] = proc{|row| row[:x] * 2}
      _(a == b).must_equal true
    end

    it "is false against a non-Namo" do
      a = Namo.new([{x: 1}, {x: 2}])
      _(a == [{x: 1}, {x: 2}]).must_equal false
      _(a == 'string').must_equal false
      _(a == nil).must_equal false
    end

    it "compares rows whose dimension mixes nil and non-nil values" do
      a = Namo.new([{symbol: 'BHP', sector: 'Mining'}, {symbol: 'CBA', sector: nil}])
      b = Namo.new([{symbol: 'CBA', sector: nil}, {symbol: 'BHP', sector: 'Mining'}])
      _(a == b).must_equal true
    end

    it "is false for differing rows when a dimension contains nil" do
      a = Namo.new([{symbol: 'BHP', sector: 'Mining'}, {symbol: 'CBA', sector: nil}])
      b = Namo.new([{symbol: 'BHP', sector: 'Mining'}, {symbol: 'CBA', sector: 'Banking'}])
      _(a == b).must_equal false
    end

    it "ignores dimension (key) order within a row" do
      a = Namo.new([{a: 1, b: 2, c: 3}])
      b = Namo.new([{c: 3, b: 2, a: 1}])
      _(a == b).must_equal true
    end

    it "is type-strict on values, consistent with the subset operators" do
      a = Namo.new([{x: 1}])
      b = Namo.new([{x: 1.0}])
      _(a == b).must_equal false
      _(a <= b).must_equal false
    end
  end

  describe "#===" do
    it "is true when dimensions and formulae match, ignoring rows" do
      a = Namo.new([{x: 1}])
      b = Namo.new([{x: 2}, {x: 3}])
      _(a === b).must_equal true
    end

    it "is false when formulae differ" do
      a = Namo.new([{x: 1}])
      b = Namo.new([{x: 1}])
      b[:doubled] = proc{|row| row[:x] * 2}
      _(a === b).must_equal false
    end

    it "is true when formulae have the same names, regardless of proc identity" do
      a = Namo.new([{x: 1}])
      a[:doubled] = proc{|row| row[:x] * 2}
      b = Namo.new([{x: 1}])
      b[:doubled] = proc{|row| row[:x] * 2}
      _(a === b).must_equal true
    end

    it "is false when dimensions differ" do
      a = Namo.new([{x: 1}])
      b = Namo.new([{y: 1}])
      _(a === b).must_equal false
    end

    it "is true when dimensions are in different order" do
      a = Namo.new([{x: 1, y: 2}])
      b = Namo.new([{y: 9, x: 8}])
      _(a === b).must_equal true
    end

    it "is false for a non-Namo and does not raise" do
      a = Namo.new([{x: 1}])
      _(a === [{x: 1}]).must_equal false
      _(a === 'string').must_equal false
      _(a === nil).must_equal false
    end

    it "drives case statement dispatch on analytical type" do
      template = Namo.new([{x: 0}])
      candidate = Namo.new([{x: 5}, {x: 6}])
      result = case candidate
               when template; :matched
               else; :not_matched
               end
      _(result).must_equal :matched
    end
  end

  describe "#eql?" do
    it "is true for same class, same data, no formulae" do
      a = Namo.new([{x: 1}, {x: 2}])
      b = Namo.new([{x: 1}, {x: 2}])
      _(a.eql?(b)).must_equal true
    end

    it "is true for same class, same data, different order" do
      a = Namo.new([{x: 1}, {x: 2}])
      b = Namo.new([{x: 2}, {x: 1}])
      _(a.eql?(b)).must_equal true
    end

    it "is true when formula names match, regardless of proc identity" do
      a = Namo.new([{x: 1}, {x: 2}])
      a[:y] = proc{|row| row[:x] * 2}
      b = Namo.new([{x: 1}, {x: 2}])
      b[:y] = proc{|row| row[:x] * 2}
      _(a.eql?(b)).must_equal true
    end

    it "is false when formula names differ" do
      a = Namo.new([{x: 1}, {x: 2}])
      a[:doubled] = proc{|row| row[:x] * 2}
      b = Namo.new([{x: 1}, {x: 2}])
      b[:tripled] = proc{|row| row[:x] * 3}
      _(a.eql?(b)).must_equal false
    end

    it "is false across different classes" do
      subclass = Class.new(Namo)
      a = Namo.new([{x: 1}, {x: 2}])
      b = subclass.new([{x: 1}, {x: 2}])
      _(a.eql?(b)).must_equal false
    end
  end

  describe "#hash" do
    it "is equal for set-equal Namos" do
      a = Namo.new([{x: 1}, {x: 2}])
      b = Namo.new([{x: 2}, {x: 1}])
      _(a.hash).must_equal b.hash
    end

    it "differs when formula names differ" do
      a = Namo.new([{x: 1}, {x: 2}])
      b = Namo.new([{x: 1}, {x: 2}])
      b[:y] = proc{|row| row[:x] * 2}
      _(a.hash).wont_equal b.hash
    end

    it "is equal when formula names match, regardless of proc identity" do
      a = Namo.new([{x: 1}, {x: 2}])
      a[:y] = proc{|row| row[:x] * 2}
      b = Namo.new([{x: 1}, {x: 2}])
      b[:y] = proc{|row| row[:x] * 2}
      _(a.hash).must_equal b.hash
    end

    it "differs across classes" do
      subclass = Class.new(Namo)
      a = Namo.new([{x: 1}, {x: 2}])
      b = subclass.new([{x: 1}, {x: 2}])
      _(a.hash).wont_equal b.hash
    end

    it "makes Namos usable as Hash keys" do
      a = Namo.new([{x: 1}, {x: 2}])
      b = Namo.new([{x: 2}, {x: 1}])
      h = {a => 'first'}
      _(h[b]).must_equal 'first'
    end
  end

  describe "#<, #<=, #>, #>=" do
    let(:small) { Namo.new([{x: 1}, {x: 2}]) }
    let(:large) { Namo.new([{x: 1}, {x: 2}, {x: 3}]) }
    let(:disjoint) { Namo.new([{x: 4}, {x: 5}]) }

    it "recognises proper subset" do
      _(small < large).must_equal true
      _(small <= large).must_equal true
      _(large > small).must_equal true
      _(large >= small).must_equal true
    end

    it "treats equal sets as <= and >= but not < or >" do
      copy = Namo.new([{x: 2}, {x: 1}])
      _(small <= copy).must_equal true
      _(small >= copy).must_equal true
      _(small < copy).must_equal false
      _(small > copy).must_equal false
    end

    it "treats disjoint sets as neither subset nor superset" do
      _(small <= disjoint).must_equal false
      _(small >= disjoint).must_equal false
      _(small < disjoint).must_equal false
      _(small > disjoint).must_equal false
    end

    it "is multiset-aware: a single row is a proper subset of two of the same row" do
      one = Namo.new([{x: 1}])
      two = Namo.new([{x: 1}, {x: 1}])
      _(one < two).must_equal true
      _(one <= two).must_equal true
      _(two <= one).must_equal false
      _(two < one).must_equal false
    end

    it "raises ArgumentError on mismatched dimensions" do
      other = Namo.new([{y: 1}])
      _ { small < other }.must_raise ArgumentError
      _ { small <= other }.must_raise ArgumentError
      _ { small > other }.must_raise ArgumentError
      _ { small >= other }.must_raise ArgumentError
    end

    it "raises TypeError on non-Namo" do
      _ { small < [{x: 1}] }.must_raise TypeError
      _ { small <= 'string' }.must_raise TypeError
      _ { small > nil }.must_raise TypeError
      _ { small >= 42 }.must_raise TypeError
    end
  end

  describe "#equal?" do
    it "is false for distinct objects" do
      a = Namo.new([{x: 1}])
      b = Namo.new([{x: 1}])
      _(a.equal?(b)).must_equal false
    end

    it "is true for the same object" do
      a = Namo.new([{x: 1}])
      _(a.equal?(a)).must_equal true
    end
  end

  describe "dimension-mismatch error message" do
    it "names both dimension lists" do
      a = Namo.new([{x: 1}])
      b = Namo.new([{y: 1}])
      err = _ { a + b }.must_raise ArgumentError
      _(err.message).must_match(/dimensions don't match/)
      _(err.message).must_match(/\[:x\]/)
      _(err.message).must_match(/\[:y\]/)
    end
  end

  describe "non-Namo comparison error message" do
    it "names the offending class" do
      a = Namo.new([{x: 1}])
      err = _ { a < 'string' }.must_raise TypeError
      _(err.message).must_match(/can't compare Namo with/)
      _(err.message).must_match(/String/)
    end
  end

  describe "non-Namo set operation error message" do
    it "raises TypeError on non-Namo for #+, #-, #&, #|, #^" do
      a = Namo.new([{x: 1}])
      _ { a + [{x: 1}] }.must_raise TypeError
      _ { a - 'string' }.must_raise TypeError
      _ { a & nil }.must_raise TypeError
      _ { a | 42 }.must_raise TypeError
      _ { a ^ :symbol }.must_raise TypeError
    end

    it "names the offending class" do
      a = Namo.new([{x: 1}])
      err = _ { a + 'string' }.must_raise TypeError
      _(err.message).must_match(/can't compare Namo with/)
      _(err.message).must_match(/String/)
    end
  end

  describe "#to_a" do
    it "returns the data as an array of hashes" do
      _(sales.to_a).must_equal sample_data
    end

    it "carries a derived dimension alongside the stored ones" do
      sales[:revenue] = proc{|row| row[:price] * row[:quantity]}
      _(sales.to_a.first).must_equal(
        {product: 'Widget', quarter: 'Q1', price: 10.0, quantity: 100, revenue: 1000.0})
    end

    it "agrees with to_h about which dimensions there are" do
      sales[:revenue] = proc{|row| row[:price] * row[:quantity]}
      _(sales.to_a.first.keys).must_equal sales.to_h.keys
      _(sales.to_a.first.keys).must_equal sales.dimensions
    end

    it "omits a formula which cannot be materialised without its arguments" do
      sales[:revenue] = proc{|row| row[:price] * row[:quantity]}
      sales[:scaled] = proc{|row, namo, factor| row[:price] * factor}
      _(sales.to_a.first.keys).wont_include :scaled
      _(sales.to_a.first.keys).must_include :revenue
      _(sales.derived_dimensions).must_include :scaled
    end

    it "raises where a carried formula's inputs were projected away, as 0.16.0 settled" do
      sales[:revenue] = proc{|row| row[:price] * row[:quantity]}
      _(->{sales[:product, :quarter].to_a}).must_raise NoMethodError
    end

    it "leaves data as the stored rows" do
      sales[:revenue] = proc{|row| row[:price] * row[:quantity]}
      _(sales.data).must_equal sample_data
      _(sales.data.first.keys).wont_include :revenue
    end

    it "returns fresh rows rather than the stored ones" do
      _(sales.to_a.first).wont_be_same_as sales.data.first
    end
  end

  describe "#group_by" do
    let(:price_data) do
      [
        {symbol: 'BHP', date: 1, close: 42.5, pe: 12.0},
        {symbol: 'BHP', date: 2, close: 43.0, pe: 12.0},
        {symbol: 'RIO', date: 1, close: 118.3, pe: 9.0},
        {symbol: 'CBA', date: 1, close: 100.0, pe: 22.0}
      ]
    end
    let(:prices) { Namo.new(price_data) }

    it "returns a Namo::Collection" do
      _(prices.group_by(:symbol)).must_be_kind_of Namo::Collection
    end

    it "has one member per distinct value of the dimension" do
      collection = prices.group_by(:symbol)
      _(collection.members.length).must_equal 3
      _(collection.members.map(&:name)).must_equal ['BHP', 'RIO', 'CBA']
    end

    it "gives each member exactly the rows matching its group value" do
      collection = prices.group_by(:symbol)
      _(collection.find('BHP').values(:date)).must_equal [1, 2]
      _(collection.find('RIO').values(:date)).must_equal [1]
    end

    it "retains the grouping dimension in each member (it is not consumed)" do
      _(prices.group_by(:symbol).find('BHP').data_dimensions).must_include :symbol
    end

    it "names each member by its group value, found via find" do
      _(prices.group_by(:symbol).find('CBA').values(:close)).must_equal [100.0]
    end

    it "carries the parent's formulae into each member" do
      prices[:cheap] = proc{|r| r[:pe] < 15}
      _(prices.group_by(:symbol).find('BHP').values(:cheap)).must_equal [true, true]
    end

    it "preserves the receiver's class in each member" do
      subclass = Class.new(Namo)
      collection = subclass.new(price_data).group_by(:symbol)
      _(collection.members.first).must_be_instance_of subclass
    end

    it "does not mutate the receiver" do
      prices.group_by(:symbol)
      _(prices.data).must_equal price_data
    end

    it "returns an empty Collection for an empty Namo" do
      collection = Namo.new.group_by(:symbol)
      _(collection).must_be_kind_of Namo::Collection
      _(collection.members).must_equal []
    end

    context "the uniform inversion law" do
      it "round-trips exactly on a data dimension" do
        _(prices.group_by(:symbol).as_detail(:symbol)).must_equal prices
      end

      it "round-trips against the materialised form on a formula dimension" do
        prices[:value_score] = proc{|r| r[:pe] < 10 ? 2 : r[:pe] < 15 ? 1 : 0}
        recovered = prices.group_by(:value_score).as_detail(:value_score)
        _(recovered).must_equal prices[*prices.data_dimensions, :value_score]
      end
    end

    context "grouping by a formula" do
      before do
        prices[:value_score] = proc{|r| r[:pe] < 10 ? 2 : r[:pe] < 15 ? 1 : 0}
      end

      it "partitions by the formula's value" do
        collection = prices.group_by(:value_score)
        _(collection.members.map(&:name).sort).must_equal [0, 1, 2]
        _(collection.find(1).values(:symbol)).must_equal ['BHP', 'BHP']
      end

      it "materialises the grouped-by formula into a data column in each member" do
        member = prices.group_by(:value_score).find(1)
        _(member.data_dimensions).must_include :value_score
        _(member.derived_dimensions).wont_include :value_score
      end

      it "alters only the grouped-by formula, carrying the rest through live" do
        prices[:tier] = proc{|r| r[:value_score] >= 1 ? 'good' : 'poor'}
        member = prices.group_by(:value_score).find(1)
        _(member.derived_dimensions).must_include :tier
        _(member.derived_dimensions).wont_include :value_score
        _(member.values(:tier)).must_equal ['good', 'good']
      end

      it "raises for a parameterised formula it cannot materialise" do
        prices[:sma] = proc{|row, namo, field, period| 0}
        _(proc{prices.group_by(:sma)}).must_raise ArgumentError
      end
    end

    context "a nil-valued grouping dimension" do
      let(:sector_data) do
        [
          {symbol: 'BHP', sector: 'Mining'},
          {symbol: 'RIO', sector: 'Mining'},
          {symbol: 'XYZ', sector: nil}
        ]
      end
      let(:stocks) { Namo.new(sector_data) }

      it "produces a nil-named member holding the nil-valued rows" do
        collection = stocks.group_by(:sector)
        nil_member = collection.members.find{|m| m.name.nil?}
        _(nil_member).wont_be_nil
        _(nil_member.values(:symbol)).must_equal ['XYZ']
      end

      it "drops no rows and still round-trips" do
        _(stocks.group_by(:sector).as_detail(:sector)).must_equal stocks
      end
    end

    context "consistency with assembly" do
      it "produces a Collection on which summary and detail behave as on an assembled one" do
        collection = prices.group_by(:symbol)
        _(collection.summary(:close, reducer: :sum).values(:member)).must_equal ['BHP', 'RIO', 'CBA']
        _(collection.detail.values(:close)).must_equal [42.5, 43.0, 118.3, 100.0]
      end
    end

    context "the boundary of the call" do
      it "raises informatively on the block form, which is not implemented" do
        error = _(proc{prices.group_by{|row| row[:symbol]}}).must_raise ArgumentError
        _(error.message).must_match(/entries\.group_by/)
      end

      it "raises informatively with no dimension at all" do
        error = _(proc{prices.group_by}).must_raise ArgumentError
        _(error.message).must_match(/dimension/)
      end
    end

    context "single-pass assembly" do
      # Collection#<< rebuilds @data = detail.data over all members-so-far on every
      # append, so appending one member per group re-materialised the data g times
      # (O(rows·groups)). group_by now hands all members to a single <<: one
      # materialisation whatever the number of groups.
      def detail_calls_assembling(namo, dimension)
        calls = 0
        tracer = TracePoint.new(:call) do |tp|
          calls += 1 if tp.method_id == :detail && tp.defined_class == Namo::Collection
        end
        tracer.enable{namo.group_by(dimension)}
        calls
      end

      it "materialises the assembled data once, whatever the number of groups" do
        few = Namo.new((1..3).map{|i| {symbol: "S#{i}", close: i.to_f}})
        many = Namo.new((1..30).map{|i| {symbol: "S#{i}", close: i.to_f}})
        _(detail_calls_assembling(few, :symbol)).must_equal 1
        _(detail_calls_assembling(many, :symbol)).must_equal 1
      end
    end
  end

  describe "#inspect" do
    it "renders the class and the rows" do
      _(Namo.new([{a: 1}]).inspect).must_equal "#<Namo [\n  {a: 1}\n]>"
    end

    it "renders an empty Namo without a row block" do
      _(Namo.new([]).inspect).must_equal "#<Namo []>"
    end

    it "shows a derived dimension with its value, in among the stored ones" do
      namo = Namo.new([{a: 1}])
      namo[:b] = proc{|row| row[:a] + 1}
      _(namo.inspect).must_equal "#<Namo [\n  {a: 1, b: 2}\n]>"
    end

    it "shows a collection-scoped derived value" do
      namo = Namo.new([{a: 1}, {a: 2}])
      namo[:total] = proc{|row, namo| namo.values(:a).sum}
      _(namo.inspect).must_equal "#<Namo [\n  {a: 1, total: 3},\n  {a: 2, total: 3}\n]>"
    end

    it "names a derived dimension on a Namo with no rows, there being nowhere else to learn of it" do
      namo = Namo.new([])
      namo[:b] = proc{|row| row[:a] + 1}
      _(namo.inspect).must_equal "#<Namo [] derived: [:b]>"
    end

    it "names a derived dimension whose formula raises, without a value" do
      namo = Namo.new([{a: 1}])
      namo[:b] = proc{|row| raise 'no value to show'}
      _(namo.inspect).must_equal "#<Namo [\n  {a: 1}\n] derived: [:b]>"
    end

    it "names a derived dimension whose formula wants arguments, without a value" do
      namo = Namo.new([{a: 1}])
      namo[:b] = proc{|row, namo, factor| row[:a] * factor}
      _(namo.inspect).must_equal "#<Namo [\n  {a: 1}\n] derived: [:b]>"
    end

    it "includes the name when there is one" do
      _(Namo.new([{a: 1}], name: :sales).inspect).must_match(/\A#<Namo :sales \[/)
    end

    it "omits the name when there is none" do
      _(Namo.new([{a: 1}]).inspect).must_match(/\A#<Namo \[/)
    end

    it "truncates beyond INSPECTED_ROWS and says how many are left" do
      namo = Namo.new((1..25).map{|i| {a: i}})
      _(namo.inspect.scan(/\{a: \d+\}/).length).must_equal Namo::INSPECTED_ROWS
      _(namo.inspect).must_match(/\.\.\. 15 more rows/)
    end

    it "does not truncate at exactly INSPECTED_ROWS" do
      namo = Namo.new((1..Namo::INSPECTED_ROWS).map{|i| {a: i}})
      _(namo.inspect).wont_match(/more rows/)
    end

    it "reports the subclass rather than Namo" do
      Object.const_set(:InspectedSubAssembly, Class.new(Namo)) unless defined?(InspectedSubAssembly)
      _(InspectedSubAssembly.new([{a: 1}]).inspect).must_match(/\A#<InspectedSubAssembly \[/)
    end

    it "does not grow with the data beyond the truncation point" do
      _(Namo.new((1..10_000).map{|i| {a: i}}).inspect.length).must_be :<, 500
    end
  end

end
