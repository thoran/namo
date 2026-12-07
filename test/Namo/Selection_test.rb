require 'date'
require 'minitest/autorun'
require 'minitest-spec-context'

require_relative '../../lib/namo'

describe Namo::Selection do
  let(:row_data) do
    {product: 'Widget', quarter: 'Q1', price: 10.0, quantity: 100, date: Date.new(2026, 1, 2)}
  end

  describe "#dimensions" do
    it "names the dimensions selected on, in order" do
      _(Namo::Selection.new(quantity: 1, product: 'Widget').dimensions).must_equal [:quantity, :product]
    end
  end

  describe "#match?" do
    {
      'a value' => [{product: 'Widget'}, {product: 'Gadget'}],
      'an Array' => [{quarter: ['Q1', 'Q2']}, {quarter: ['Q3']}],
      'a bounded Range' => [{price: 5.0..15.0}, {price: 20.0..30.0}],
      'an endless Range of Dates' => [{date: Date.new(2026, 1, 1)..}, {date: Date.new(2026, 1, 3)..}],
      'a beginless Range of Strings' => [{quarter: ..'Q2'}, {quarter: ..'Q0'}],
      'a Proc' => [{quantity: ->(v){v > 50}}, {quantity: ->(v){v > 500}}],
      'a Regexp' => [{product: /^W/}, {product: /^G/}],
      'a Regexp against a number' => [{price: /^10/}, {price: /^25/}],
      'nil on a missing dimension' => [{missing: nil}, {missing: 1}],
      'several dimensions' => [{product: 'Widget', quantity: 50..}, {product: 'Widget', quantity: ..50}],
    }.each do |kind, (matching, failing)|
      it "matches a Hash by #{kind}" do
        _(Namo::Selection.new(matching).match?(row_data)).must_equal true
        _(Namo::Selection.new(failing).match?(row_data)).must_equal false
      end

      it "matches a Row by #{kind}" do
        row = Namo::Row.new(row_data, Namo::Formulae.new)
        _(Namo::Selection.new(matching).match?(row)).must_equal true
        _(Namo::Selection.new(failing).match?(row)).must_equal false
      end
    end

    it "matches a Row on a formula" do
      row = Namo::Row.new(row_data, Namo::Formulae.new(revenue: proc{|r| r[:price] * r[:quantity]}))
      _(Namo::Selection.new(revenue: 1000.0).match?(row)).must_equal true
      _(Namo::Selection.new(revenue: 999.0).match?(row)).must_equal false
    end

    it "matches where a Proc returns anything truthy" do
      _(Namo::Selection.new(price: ->(v){'truthy'}).match?(row_data)).must_equal true
      _(Namo::Selection.new(price: ->(v){nil}).match?(row_data)).must_equal false
    end

    it "stops at the first dimension which doesn't match" do
      called = false
      _(Namo::Selection.new(product: 'Gadget', price: ->(v){called = true}).match?(row_data)).must_equal false
      _(called).must_equal false
    end
  end
end
