require 'spec_helper'

RSpec.describe Rubyzen::Collections::RegexpsCollection do
  let(:file) do
    parse_ruby(<<~'RUBY')
      FIRST = /^abc$/
      SECOND = /\Adef\z/
      class Foo
        def bar(value)
          value.match?(/ghi/)
        end
      end
    RUBY
  end

  let(:regexps) { file.regexps }

  it 'finds literals in constants and method bodies' do
    expect(regexps.map(&:pattern)).to contain_exactly('^abc$', '\Adef\z', 'ghi')
  end

  it 'returns the same collection type from filter' do
    result = regexps.filter { |regexp| regexp.pattern.include?('^') }

    expect(result).to be_a(described_class)
    expect(result.map(&:pattern)).to eq(['^abc$'])
  end

  describe 'CollectionFilterProvider' do
    it 'supports with_name' do
      expect(regexps.with_name('/ghi/').size).to eq(1)
    end
  end
end
