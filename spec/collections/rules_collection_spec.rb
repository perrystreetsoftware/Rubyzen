require 'spec_helper'

RSpec.describe Rubyzen::Collections::RulesCollection do
  let(:file) do
    parse_ruby(<<~'RUBY', file_path: '/project/spec/rubyzen/controllers/no_ifs_lint_spec.rb')
      RSpec.describe 'No ifs' do
        let(:rule) { Rubyzen::Rule.new(description: 'No ifs.', id: 'no-ifs', disclosure: :upfront) }
        let(:size_rule) { Rubyzen::Rule.new(description: 'Short methods.', id: 'short-methods') }
        let(:dynamic_rule) { Rubyzen::Rule.new(description: "No #{kind}.", id: 'dynamic') }
        let(:other) { Other::Rule.new(description: 'Not a Rubyzen rule.') }
      end
    RUBY
  end

  let(:rules) { file.rules }

  it 'finds only Rubyzen::Rule constructions' do
    expect(rules).to be_a(described_class)
    expect(rules.size).to eq(3)
  end

  it 'filters by name, which is the id' do
    expect(rules.with_name('short-methods').map(&:description)).to eq(['Short methods.'])
  end

  it 'filters with a block' do
    expect(rules.filter { |rule| rule.problems.any? }.size).to eq(1)
  end

  it 'returns the same collection type from filter' do
    expect(rules.filter(&:static?)).to be_a(described_class)
  end
end
