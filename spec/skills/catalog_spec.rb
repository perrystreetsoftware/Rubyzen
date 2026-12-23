require 'spec_helper'

RSpec.describe Rubyzen::Skills::Catalog, :skills do
  def catalog
    described_class.load(load_config(rules: ['spec/rubyzen']))
  end

  def problems
    catalog
    raise 'expected the catalog to fail'
  rescue Rubyzen::Skills::Error => e
    e.message
  end

  before { FileUtils.mkdir_p(File.join(project_root, 'spec/rubyzen')) }

  it 'takes the category from the folder of the rule file and sorts the rules by id' do
    write_rule('spec/rubyzen/controllers/no_ifs_lint_spec.rb', description: 'No ifs.')
    write_rule('spec/rubyzen/controllers/nested/few_lines_lint_spec.rb', description: 'Few lines.')
    write_rule('spec/rubyzen/models/anything_spec.rb', description: 'Any.', category: 'repos')

    entries = catalog.entries

    expect(entries.map { |entry| [entry.id, entry.category, entry.disclosure] }).to eq(
      [%w[anything repos], %w[few-lines controllers], %w[no-ifs controllers]].map { |id, category| [id, category, :progressive] }
    )
    expect(entries.first.line).to eq(2)
    expect(entries.first.description).to eq('Any.')
  end

  it 'groups the rules by disclosure and layer' do
    write_rule('spec/rubyzen/core/always_spec.rb', description: 'Always.', disclosure: :upfront)
    write_rule('spec/rubyzen/core/later_spec.rb', description: 'Later.', disclosure: :deferred)
    write_rule('spec/rubyzen/models/model_spec.rb', description: 'Model.')

    expect(catalog.upfront.map(&:id)).to eq(['always'])
    expect(catalog.deferred.map(&:id)).to eq(['later'])
    expect(catalog.layers).to eq(['models'])
    expect(catalog.progressive_in('models').map(&:id)).to eq(['model'])
  end

  it 'lists the lint rule files without a Rubyzen::Rule, but not the helpers' do
    write_rule('spec/rubyzen/models/model_spec.rb', description: 'Model.')
    write_project_file('spec/rubyzen/models/legacy_lint_spec.rb', "RSpec.describe('Legacy') { it { expect(1).to eq(1) } }\n")
    write_project_file('spec/rubyzen/shared_context.rb', "RSpec.shared_context('x') {}\n")
    write_project_file('spec/rubyzen/empty_spec.rb', "# frozen_string_literal: true\n")

    expect(catalog.files_without_rules).to eq(%w[spec/rubyzen/empty_spec.rb spec/rubyzen/models/legacy_lint_spec.rb])
  end

  it 'does not count helper files as lint rules without a Rubyzen::Rule' do
    write_rule('spec/rubyzen/models/model_spec.rb', description: 'Model.')
    write_project_file('spec/rubyzen/test_helper.rb', "require 'minitest'\n")
    write_project_file('spec/rubyzen/spec_helper.rb', "require 'rspec'\n")

    expect(catalog.files_without_rules).to be_empty
  end

  it 'skips the excluded files, also when they build rules dynamically' do
    write_rule('spec/rubyzen/models/model_spec.rb', description: 'Model.')
    write_project_file('spec/rubyzen/support/builder.rb', "def rule_for(layer) = Rubyzen::Rule.new(description: \"No \#{layer}.\")\n")

    config = load_config(rules: ['spec/rubyzen'])
    expect { described_class.load(config) }.to raise_error(Rubyzen::Skills::Error, /must be a literal/)

    write_config('rules' => 'spec/rubyzen', 'exclude' => ['spec/rubyzen/support/**/*.rb'])
    expect(described_class.load(load_config).entries.map(&:id)).to eq(['model'])
  end

  it 'reads UTF-8 file names when the default external encoding is not UTF-8' do
    write_rule('spec/rubyzen/models/règle_spec.rb', description: 'Une règle.')
    original = Encoding.default_external
    verbose, $VERBOSE = $VERBOSE, nil
    Encoding.default_external = Encoding::US_ASCII

    expect(catalog.entries.map(&:file_path)).to eq([File.join(project_root, 'spec/rubyzen/models/règle_spec.rb')])
  ensure
    Encoding.default_external = original
    $VERBOSE = verbose
  end

  it 'ignores links to folders and files inside the rules directory, so they do not move or repeat rules' do
    write_rule('spec/rubyzen/zed/model_spec.rb', description: 'Model.')
    FileUtils.mkdir_p(File.join(project_root, 'spec/rubyzen/a'))
    File.symlink('../zed', File.join(project_root, 'spec/rubyzen/a/link'))
    File.symlink('zed', File.join(project_root, 'spec/rubyzen/aliased'))
    File.symlink('../zed/model_spec.rb', File.join(project_root, 'spec/rubyzen/a/copy_spec.rb'))

    expect(catalog.entries.map { |entry| [entry.id, entry.category] }).to eq([%w[model zed]])
  end

  it 'reads the rules in a symbolically linked folder' do
    write_rule('shared/models/linked_spec.rb', description: 'Linked.')
    File.symlink(File.join(project_root, 'shared/models'), File.join(project_root, 'spec/rubyzen/models'))

    expect(catalog.entries.map { |entry| [entry.id, entry.category] }).to eq([%w[linked models]])
  end

  it 'reports a symbolic link to a missing folder instead of dropping its rules' do
    File.symlink('../../shared/missing', File.join(project_root, 'spec/rubyzen/jobs'))

    expect(problems).to include('spec/rubyzen/jobs: the symbolic link points to ../../shared/missing, which does not exist')
  end

  it 'ignores a symbolic link to a missing file when the link is excluded' do
    write_rule('spec/rubyzen/models/model_spec.rb', description: 'Model.')
    FileUtils.mkdir_p(File.join(project_root, 'spec/rubyzen/support'))
    File.symlink('missing.rb', File.join(project_root, 'spec/rubyzen/support/helper.rb'))
    write_config('rules' => 'spec/rubyzen', 'exclude' => 'spec/rubyzen/support/**/*.rb')

    expect(described_class.load(load_config).entries.map(&:id)).to eq(['model'])
  end

  it 'matches the exclude patterns when the rules directory is a symbolic link' do
    write_rule('shared/models/model_spec.rb', description: 'Model.')
    write_project_file('shared/builder.rb', "Rubyzen::Rule.new(description: text)\n")
    File.symlink('../shared', File.join(project_root, 'spec/linked'))
    write_config('rules' => 'spec/linked', 'exclude' => 'spec/linked/builder.rb')

    expect(described_class.load(load_config).entries.map { |entry| [entry.id, entry.category] }).to eq([%w[model models]])
  end

  it 'ignores hidden files such as the ._x_spec.rb files of macOS' do
    write_rule('spec/rubyzen/models/model_spec.rb', description: 'Model.')
    write_project_file('spec/rubyzen/models/._model_spec.rb', "\x00\x05\x16\x07\xFF".b)

    expect(catalog.entries.map(&:id)).to eq(['model'])
    expect(catalog.files_without_rules).to be_empty
  end

  it 'allows an upfront rule without a category' do
    write_rule('spec/rubyzen/everywhere_spec.rb', description: 'Everywhere.', disclosure: :upfront)

    expect(catalog.upfront.map(&:category)).to eq([nil])
  end

  describe '#warnings' do
    def warnings_for(source)
      write_project_file('spec/rubyzen/models/x_spec.rb', source)
      catalog.warnings
    end

    it 'reports a rule that the code creates through an alias' do
      expect(warnings_for("R = Rubyzen::Rule\nR.new(description: 'X.')\n")).to contain_exactly(
        'spec/rubyzen/models/x_spec.rb:1: the skill does not include rules that `R = Rubyzen::Rule` creates. ' \
        'Call `Rubyzen::Rule.new` with its full name.'
      )
    end

    it 'reports Rule.new without its namespace' do
      expect(warnings_for("module Rubyzen\n  Rule.new(description: 'X.')\nend\n"))
        .to contain_exactly(start_with('spec/rubyzen/models/x_spec.rb:2: the skill does not include rules that `Rule.new` creates.'))
    end

    it 'reports a subclass and a method that returns the class' do
      expect(warnings_for("class LayerRule < Rubyzen::Rule\nend\ndef rule_class = ::Rubyzen::Rule\n"))
        .to contain_exactly(include('x_spec.rb:1:'), include('x_spec.rb:3:'))
    end

    it 'reports an alias also when the file has a rule that the catalog reads' do
      expect(warnings_for("Rubyzen::Rule.new(description: 'Y.')\nR = Rubyzen::Rule\n")).to contain_exactly(include('x_spec.rb:2:'))
      expect(catalog.entries.map(&:id)).to eq(['x'])
    end

    it 'does not report full names, type checks, nested constants and other classes' do
      expect(warnings_for(<<~RUBY)).to be_empty
        ::Rubyzen::Rule.new(description: 'X.')
        rule.is_a?(Rubyzen::Rule)
        Rubyzen::Rule::DISCLOSURES
        Billing::Rule.new(amount: 1)
        Rule.all
      RUBY
    end
  end

  describe 'problems' do
    it 'reports every definition that is not literal, with its location' do
      write_project_file('spec/rubyzen/models/a_spec.rb', "Rubyzen::Rule.new(description: text)\n")
      write_project_file('spec/rubyzen/models/b_spec.rb', "\nRubyzen::Rule.new { fix_hint 'x' }\n")

      expect(problems).to include("spec/rubyzen/models/a_spec.rb:1: `description` must be a literal")
        .and include('spec/rubyzen/models/b_spec.rb:2: Rubyzen::Rule requires a description')
    end

    it 'reports a syntax error instead of dropping the rules of the file' do
      write_project_file('spec/rubyzen/models/broken_spec.rb', "Rubyzen::Rule.new(description: 'x'\n")

      expect(problems).to match(%r{spec/rubyzen/models/broken_spec.rb:\d+: syntax error})
    end

    it 'reports a file that is not UTF-8' do
      write_project_file('spec/rubyzen/models/binary_spec.rb', "\xFF\xFE".b)

      expect(problems).to include('binary_spec.rb: the file is not valid UTF-8')
    end

    it 'reports two rules with one id' do
      write_project_file('spec/rubyzen/models/twice_spec.rb', <<~RUBY)
        let(:one) { Rubyzen::Rule.new(description: 'One.') }
        let(:two) { Rubyzen::Rule.new(description: 'Two.') }
      RUBY

      expect(problems).to include('spec/rubyzen/models/twice_spec.rb:1: the rule id "twice" is also used at ' \
                                  'spec/rubyzen/models/twice_spec.rb:2')
    end

    it 'reports an explicit id that another file derives' do
      write_rule('spec/rubyzen/models/twice_spec.rb', description: 'One.')
      write_rule('spec/rubyzen/repos/other_spec.rb', description: 'Two.', id: 'twice')

      expect(problems).to include('the rule id "twice" is also used')
    end

    it 'reports a progressive rule without a category' do
      write_rule('spec/rubyzen/root_spec.rb', description: 'Root.')

      expect(problems).to include('spec/rubyzen/root_spec.rb:2: the rule has no category')
    end

    it 'reports a folder that cannot be a category' do
      write_rule('spec/rubyzen/View Models/x_spec.rb', description: 'X.')

      expect(problems).to include('the folder name "View Models" cannot be a category')
    end

    it 'does not need a category from the folder for upfront and deferred rules' do
      write_rule('spec/rubyzen/View Models/x_spec.rb', description: 'X.', disclosure: :upfront)
      write_rule('spec/rubyzen/View Models/y_spec.rb', description: 'Y.', disclosure: :deferred)

      expect(catalog.entries.map(&:category)).to eq([nil, nil])
    end

    context 'without permission to read', if: Process.uid != 0 do
      after { Dir.glob(File.join(project_root, 'spec/rubyzen/**/*')).each { |path| File.chmod(0o755, path) } }

      it 'reports a file that it cannot read' do
        File.chmod(0o000, write_rule('spec/rubyzen/models/secret_spec.rb', description: 'Secret.'))

        expect(problems).to include('spec/rubyzen/models/secret_spec.rb: cannot read the file')
      end

      it 'reports a folder that it cannot read' do
        write_rule('spec/rubyzen/models/secret_spec.rb', description: 'Secret.')
        File.chmod(0o000, File.join(project_root, 'spec/rubyzen/models'))

        expect(problems).to include('spec/rubyzen/models: cannot read the folder')
      end
    end

    it 'reports two spellings of one category' do
      write_rule('spec/rubyzen/failure_codes/a_spec.rb', description: 'A.')
      write_rule('spec/rubyzen/models/b_spec.rb', description: 'B.', category: 'failure-codes')

      expect(problems).to include('the categories "failure-codes" and "failure_codes" are spellings of one category')
    end
  end
end
