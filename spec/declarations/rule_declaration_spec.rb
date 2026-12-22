require 'spec_helper'

RSpec.describe Rubyzen::Declarations::RuleDeclaration do
  let(:path) { '/project/spec/rubyzen/controllers/no_if_statements_in_controllers_lint_spec.rb' }

  def rule_in(source, file_path: path)
    rules = parse_ruby(source, file_path:).rules
    expect(rules.size).to eq(1)
    rules.first
  end

  describe 'the block DSL' do
    let(:rule) do
      rule_in(<<~'SOURCE')
        RSpec.describe 'No if statements in controllers' do
          let(:rule) do
            Rubyzen::Rule.new do
              description 'Controllers do not contain if statements.'
              category :controllers
              disclosure :upfront
              rationale <<~TEXT
                Controllers only orchestrate.
                Branching is business logic.
              TEXT
              fix_hint 'Move the condition into a Service.'
              bad_example <<~RUBY
                def index
                  return if banned?
                end
              RUBY
              good_example 'Services::Index.new.call'
            end
          end
        end
      SOURCE
    end

    it 'reads every section' do
      expect(rule.description).to eq('Controllers do not contain if statements.')
      expect(rule.rationale).to eq("Controllers only orchestrate.\nBranching is business logic.")
      expect(rule.fix_hint).to eq('Move the condition into a Service.')
      expect(rule.bad_example).to eq("def index\n  return if banned?\nend")
      expect(rule.good_example).to eq('Services::Index.new.call')
      expect(rule.category).to eq('controllers')
      expect(rule.disclosure).to eq(:upfront)
    end

    it 'has no problems' do
      expect(rule.problems).to be_empty
      expect(rule).to be_static
    end

    it 'derives the id from the file name' do
      expect(rule.id).to eq('no-if-statements-in-controllers')
      expect(rule.name).to eq(rule.id)
      expect(rule.explicit_id).to be_nil
    end

    it 'reports the location of the definition' do
      expect(rule.file_path).to eq(path)
      expect(rule.line).to eq(3)
      expect(rule.source_code).to start_with('Rubyzen::Rule.new do')
    end

    it 'builds the Rubyzen::Rule that the lint rule builds at run time' do
      runtime = Rubyzen::Rule.new do
        description 'Controllers do not contain if statements.'
        rationale "Controllers only orchestrate.\nBranching is business logic.\n"
        fix_hint 'Move the condition into a Service.'
        bad_example "def index\n  return if banned?\nend\n"
        good_example 'Services::Index.new.call'
      end

      expect(rule.to_rule.message).to eq(runtime.message)
    end
  end

  describe 'the other forms of Rubyzen::Rule.new' do
    it 'reads keywords' do
      rule = rule_in("RULE = Rubyzen::Rule.new(description: 'Short.', id: 'short', category: 'models', disclosure: :deferred)")

      expect([rule.description, rule.id, rule.explicit_id, rule.category, rule.disclosure])
        .to eq(['Short.', 'short', 'short', 'models', :deferred])
    end

    it 'reads a block with a parameter' do
      rule = rule_in("Rubyzen::Rule.new do |r|\n  r.description 'Short.'\n  r.fix_hint 'Fix.'\nend")

      expect([rule.description, rule.fix_hint]).to eq(['Short.', 'Fix.'])
    end

    it 'reads a numbered block parameter' do
      expect(rule_in("Rubyzen::Rule.new { _1.description 'Short.' }").description).to eq('Short.')
    end

    it 'reads the it block parameter of Ruby 3.4' do
      ast = RuboCop::AST::ProcessedSource.new("Rubyzen::Rule.new { it.description 'Short.' }", 3.4, path).ast
      rules = Rubyzen::Declarations::FileDeclaration.new(path, ast).rules

      expect(rules.map(&:description)).to eq(['Short.'])
    end

    it 'reads ::Rubyzen::Rule' do
      expect(rule_in("::Rubyzen::Rule.new(description: 'Short.')").description).to eq('Short.')
    end

    it 'reads frozen and continued string literals' do
      rule = rule_in("Rubyzen::Rule.new(description: 'Short.'.freeze, rationale: 'One ' \\\n 'two.', fix_hint: -'Fix.')")

      expect([rule.description, rule.rationale, rule.fix_hint]).to eq(['Short.', 'One two.', 'Fix.'])
    end

    it 'keeps the last value of a section that is set twice, like the builder' do
      expect(rule_in("Rubyzen::Rule.new { description 'One.'; description 'Two.' }").description).to eq('Two.')
    end

    it 'reads a rule in a Minitest class' do
      rule = rule_in(<<~RUBY, file_path: '/project/test/rubyzen/models/test_no_callbacks.rb')
        class NoCallbacksTest < Minitest::Test
          RULE = Rubyzen::Rule.new { description 'Models have no callbacks.' }
        end
      RUBY

      expect(rule.id).to eq('no-callbacks')
      expect(rule.description).to eq('Models have no callbacks.')
    end

    it 'reports the class that contains a Minitest RULE constant' do
      rule = rule_in("module Architecture\n  class NoIfsTest < Minitest::Test\n    RULE = Rubyzen::Rule.new(description: 'x')\n  end\nend")

      expect(rule.class_name).to eq('Architecture::NoIfsTest')
      expect(rule_in("RULE = Rubyzen::Rule.new(description: 'x')").class_name).to be_nil
    end

    it 'reads a safe navigation call' do
      expect(rule_in("Rubyzen::Rule&.new(description: 'Short.')").description).to eq('Short.')
    end

    it 'reads section calls on self and on the first parameter of a block that Ruby evaluates on the builder' do
      expect(rule_in("Rubyzen::Rule.new { self.description 'Short.' }").description).to eq('Short.')
      expect(rule_in("Rubyzen::Rule.new { |r, _| r.description 'Short.'; fix_hint 'Fix.' }").fix_hint).to eq('Fix.')
    end

    it 'reads parenthesized and unary plus literals' do
      expect(rule_in("Rubyzen::Rule.new(description: ('Short.'), fix_hint: +'Fix.')").fix_hint).to eq('Fix.')
    end

    it 'reads an optional block parameter, which Ruby sets to the builder' do
      expect(rule_in("Rubyzen::Rule.new { |r = nil| r.description 'Short.' }").description).to eq('Short.')
    end

    it 'accepts nil keywords next to a block, as Rubyzen::Rule does' do
      expect(rule_in("Rubyzen::Rule.new(description: nil) { description 'Short.' }").description).to eq('Short.')
    end

    it 'reads Integer, Float, true and false literals, as Rubyzen::Rule converts them' do
      rule = rule_in("Rubyzen::Rule.new(description: 'Short.', id: 123, rationale: false, fix_hint: 1.5)")

      expect([rule.id, rule.rationale, rule.fix_hint]).to eq(%w[123 false 1.5])
    end

    it 'ignores other classes named Rule' do
      expect(parse_ruby("Lint::Rule.new(description: 'x')\nRule.new(description: 'y')").rules).to be_empty
    end
  end

  describe '#problems' do
    def problems_of(source)
      rule_in(source).problems.map(&:to_s)
    end

    it 'reports an interpolated String' do
      expect(problems_of("Rubyzen::Rule.new { description \"No \#{kind}.\" }"))
        .to contain_exactly(/line 1: `description` must be a literal String or Symbol/)
    end

    it 'reports an interpolated heredoc' do
      source = "Rubyzen::Rule.new do\n  description 'Short.'\n  rationale <<~TEXT\n    Because \#{reason}.\n  TEXT\nend"

      expect(problems_of(source)).to contain_exactly(/line 3: `rationale` must be a literal/)
    end

    it 'reports a variable and a method call' do
      expect(problems_of("Rubyzen::Rule.new(description: text, fix_hint: hint(1))").size).to eq(2)
    end

    it 'reports a Hash in braces, which Rubyzen::Rule rejects' do
      expect(problems_of("Rubyzen::Rule.new({ description: 'Short.' })")).to contain_exactly(/not a Hash/)
    end

    it 'reports String keys' do
      expect(problems_of("Rubyzen::Rule.new('description' => 'Short.')")).to contain_exactly(/use Symbol keywords/)
    end

    it 'reports __FILE__, whose value at run time is another path' do
      expect(problems_of('Rubyzen::Rule.new(description: __FILE__)')).to contain_exactly(/must be a literal/)
    end

    it 'reports a String with an incorrect byte sequence' do
      expect(problems_of(%q{Rubyzen::Rule.new(description: "bad \xff byte")})).to contain_exactly(/must be a literal/)
    end

    ['|(r)|', '|*r|', '|**r|', '|&r|', '|k:|'].each do |parameters|
      it "reports the block parameters #{parameters}, which do not give the builder" do
        expect(problems_of("Rubyzen::Rule.new { #{parameters} r.description 'Short.' }"))
          .to contain_exactly(/no parameter or one plain parameter/)
      end
    end

    it 'reports a unary minus on a Symbol, which Ruby does not define' do
      expect(problems_of("Rubyzen::Rule.new(description: 'x', disclosure: -:upfront)")).to contain_exactly(/must be a literal/)
    end

    it 'reports a keyword splat' do
      expect(problems_of('Rubyzen::Rule.new(**sections)')).to contain_exactly(/keyword splat/)
    end

    it 'reports positional arguments' do
      expect(problems_of("Rubyzen::Rule.new('Short.')")).to contain_exactly(/takes keywords only/)
    end

    it 'reports keywords and a block together' do
      expect(problems_of("Rubyzen::Rule.new(id: 'x') { description 'Short.' }")).to contain_exactly(/not both/)
    end

    it 'reports an unknown section' do
      expect(problems_of("Rubyzen::Rule.new { description 'Short.'; why 'Because.' }"))
        .to contain_exactly(/`why` is not a section of Rubyzen::Rule/)
    end

    it 'reports a statement that is not a section call' do
      expect(problems_of("Rubyzen::Rule.new { description 'Short.' if strict? }"))
        .to contain_exactly(/may contain only section calls/)
    end

    it 'reports a section call on another receiver in a block with a parameter' do
      expect(problems_of("Rubyzen::Rule.new { |r| description 'Short.' }")).to contain_exactly(/may contain only section calls/)
    end

    it 'reports a missing description, as Rubyzen::Rule does' do
      expect(problems_of("Rubyzen::Rule.new { rationale 'Why.' }")).to contain_exactly(/requires a description/)
    end

    it 'reports an invalid id, category or disclosure, as Rubyzen::Rule does' do
      expect(problems_of("Rubyzen::Rule.new(description: 'x', disclosure: :always)")).to contain_exactly(/disclosure :always/)
    end

    it 'has no sections when it has problems' do
      rule = rule_in("Rubyzen::Rule.new(description: 'Short.', fix_hint: hint)")

      expect([rule.description, rule.disclosure, rule.explicit_id]).to all(be_nil)
      expect(rule).not_to be_static
      expect { rule.to_rule }.to raise_error(Rubyzen::Error, /no_if_statements_in_controllers_lint_spec.rb:1: `fix_hint`/)
    end
  end

  describe '.derive_id' do
    {
      'no_if_statements_in_controllers_lint_spec.rb' => 'no-if-statements-in-controllers',
      'repos_spec.rb' => 'repos',
      'no_arguments_named_biz_test.rb' => 'no-arguments-named-biz',
      'test_no_callbacks.rb' => 'no-callbacks',
      'shared_context.rb' => 'shared-context',
      'NoIfs.rb' => 'noifs'
    }.each do |file, id|
      it "derives #{id.inspect} from #{file}" do
        expect(described_class.derive_id("/project/spec/#{file}")).to eq(id)
      end
    end
  end
end
