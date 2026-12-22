require 'spec_helper'

RSpec.describe Rubyzen::Rule do
  let(:full_rule) do
    described_class.new(
      description: 'Controllers do not contain if statements.',
      rationale: 'Controllers only orchestrate; branching belongs in a Service.',
      fix_hint: 'Move the condition into a Service step.',
      bad_example: 'return error if banned?',
      good_example: 'Services::Update.new.call'
    )
  end

  describe '#initialize' do
    it 'requires a description' do
      expect { described_class.new(rationale: 'Why') }.to raise_error(ArgumentError, /description/)
    end

    it 'rejects a blank description' do
      expect { described_class.new(description: "  \n") }.to raise_error(ArgumentError, /requires a description/)
    end

    it 'is frozen' do
      expect(full_rule).to be_frozen
    end

    it 'strips surrounding whitespace from text sections' do
      rule = described_class.new(description: "  Short rule.\n", rationale: "Because.\n")

      expect(rule.description).to eq('Short rule.')
      expect(rule.rationale).to eq('Because.')
    end

    it 'treats blank optional sections as nil' do
      rule = described_class.new(description: 'Short rule.', rationale: '', fix_hint: "  \n")

      expect(rule.rationale).to be_nil
      expect(rule.fix_hint).to be_nil
    end

    it 'keeps the indentation of heredoc examples' do
      rule = described_class.new(description: 'Short rule.', bad_example: <<~RUBY)
        def call
          return if banned?
        end
      RUBY

      expect(rule.bad_example).to eq("def call\n  return if banned?\nend")
    end
  end

  describe 'block DSL' do
    it 'builds the same rule as the keywords' do
      rule = described_class.new do
        description 'Controllers do not contain if statements.'
        rationale 'Controllers only orchestrate; branching belongs in a Service.'
        fix_hint 'Move the condition into a Service step.'
        bad_example 'return error if banned?'
        good_example 'Services::Update.new.call'
      end

      expect(rule.message).to eq(full_rule.message)
    end

    it 'keeps the indentation of heredoc examples' do
      rule = described_class.new do
        description 'Short rule.'
        bad_example <<~RUBY
          def call
            return if banned?
          end
        RUBY
      end

      expect(rule.bad_example).to eq("def call\n  return if banned?\nend")
    end

    it 'yields the builder to a block that declares a parameter' do
      fix = 'Use the method from the surrounding scope.'
      rule = described_class.new do |r|
        r.description 'Short rule.'
        r.fix_hint fix
      end

      expect(rule.fix_hint).to eq(fix)
    end

    it 'requires a description' do
      expect { described_class.new { rationale 'Why' } }.to raise_error(ArgumentError, /requires a description/)
    end

    it 'rejects keywords and a block together' do
      expect {
        described_class.new(description: 'Short rule.') { fix_hint 'Do this.' }
      }.to raise_error(ArgumentError, /keywords or in a block, not both/)
    end

    it 'rejects unknown sections' do
      expect { described_class.new { description 'Short rule.'; why 'Because.' } }.to raise_error(NoMethodError, /why/)
    end

    it 'is frozen' do
      expect(described_class.new { description 'Short rule.' }).to be_frozen
    end
  end

  describe '#message' do
    it 'renders every provided section, separated by blank lines' do
      expect(full_rule.message).to eq(<<~MESSAGE.chomp)
        RULE: Controllers do not contain if statements.

        WHY: Controllers only orchestrate; branching belongs in a Service.

        HOW TO FIX: Move the condition into a Service step.

        BAD:
        return error if banned?

        GOOD:
        Services::Update.new.call
      MESSAGE
    end

    it 'omits sections that were not provided' do
      rule = described_class.new(description: 'Short rule.', fix_hint: 'Do this.')

      expect(rule.message).to eq("RULE: Short rule.\n\nHOW TO FIX: Do this.")
    end

    it 'is also the string form of the rule' do
      expect(full_rule.to_s).to eq(full_rule.message)
    end
  end

  describe 'skill metadata' do
    it 'defaults to no id, no category and the progressive disclosure' do
      rule = described_class.new(description: 'Short rule.')

      expect(rule.id).to be_nil
      expect(rule.category).to be_nil
      expect(rule.disclosure).to eq(:progressive)
    end

    it 'accepts the metadata as keywords' do
      rule = described_class.new(description: 'Short rule.', id: 'short-rule', category: :failure_codes, disclosure: 'upfront')

      expect(rule.id).to eq('short-rule')
      expect(rule.category).to eq('failure_codes')
      expect(rule.disclosure).to eq(:upfront)
    end

    it 'accepts the metadata in the block DSL' do
      rule = described_class.new do
        id 'short-rule'
        category :controllers
        disclosure :deferred
        description 'Short rule.'
      end

      expect([rule.id, rule.category, rule.disclosure]).to eq(['short-rule', 'controllers', :deferred])
    end

    it 'treats metadata alone as keywords for the both-forms check' do
      expect {
        described_class.new(category: :controllers) { description 'Short rule.' }
      }.to raise_error(ArgumentError, /not both/)
    end

    it 'does not change the failure message' do
      rule = described_class.new(description: 'Short rule.', id: 'short-rule', category: :controllers)

      expect(rule.message).to eq('RULE: Short rule.')
    end

    ['Short Rule', 'short_rule', 'short--rule', '-short', 'short-'].each do |id|
      it "rejects the id #{id.inspect}" do
        expect { described_class.new(description: 'Short rule.', id:) }.to raise_error(ArgumentError, /id "#{id}" is not valid/)
      end
    end

    ['Controllers', 'view model', 'failure__codes', '_private'].each do |category|
      it "rejects the category #{category.inspect}" do
        expect {
          described_class.new(description: 'Short rule.', category:)
        }.to raise_error(ArgumentError, /category "#{category}" is not valid/)
      end
    end

    it 'treats a blank disclosure as the default, like a blank id or category' do
      rule = described_class.new(description: 'Short rule.', disclosure: ' ', id: '', category: '')

      expect([rule.disclosure, rule.id, rule.category]).to eq([:progressive, nil, nil])
    end

    it 'rejects an unknown disclosure' do
      expect {
        described_class.new(description: 'Short rule.', disclosure: :always)
      }.to raise_error(ArgumentError, /disclosure :always is not valid: use one of :upfront, :progressive, :deferred/)
    end
  end
end
