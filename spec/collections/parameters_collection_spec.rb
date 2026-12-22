require 'spec_helper'

RSpec.describe Rubyzen::Collections::ParametersCollection do
  let(:file) do
    parse_ruby(<<~RUBY)
      class Foo
        def bar(name, age); end
      end
    RUBY
  end

  let(:parameters) { file.classes.first.instance_methods.first.parameters }

  describe 'CollectionFilterProvider' do
    it 'supports with_name' do
      result = parameters.with_name(:name)
      expect(result.size).to eq(1)
    end

    it 'supports without_name' do
      result = parameters.without_name(:name)
      expect(result.size).to eq(1)
      expect(result.first.name).to eq(:age)
    end
  end

  describe '#keyword_rest' do
    let(:file) do
      parse_ruby(<<~RUBY)
        class Foo
          def bar(a, **opts); end
          def baz(b:, **); end
          def qux(*args, c: 1); end
        end
      RUBY
    end

    it 'returns a ParametersCollection of only keyword rest parameters' do
      result = file.classes.first.instance_methods.parameters.keyword_rest
      expect(result).to be_a(described_class)
      expect(result.map(&:name)).to eq([:opts, :**])
    end
  end
end
