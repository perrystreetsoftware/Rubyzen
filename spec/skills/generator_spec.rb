require 'spec_helper'

RSpec.describe Rubyzen::Skills::Generator, :skills do
  before do
    write_config('rules' => 'spec/rubyzen', 'categories' => { 'models' => 'Rules for models.' })
    write_rule('spec/rubyzen/models/no_callbacks_lint_spec.rb', description: 'Models have no callbacks.')
  end

  let(:generator) { described_class.new(load_config) }

  it 'generates the skill files and reports the catalog' do
    result = generator.generate

    expect(result.catalog.entries.map(&:id)).to eq(['no-callbacks'])
    expect(result.summary.written).to eq(%w[SKILL.md references/models.md references/models/no-callbacks.md])
    expect(result.warnings).to be_empty
    expect(project_files('.agents/skills/rubyzen')).to eq(result.files.keys.sort)
  end

  it 'updates only what changed and removes the pages of deleted rules' do
    write_rule('spec/rubyzen/models/no_scopes_lint_spec.rb', description: 'Models have no scopes.')
    generator.generate
    File.delete(File.join(project_root, 'spec/rubyzen/models/no_scopes_lint_spec.rb'))

    summary = generator.generate.summary

    expect(summary.written).to eq(%w[SKILL.md references/models.md])
    expect(summary.unchanged).to eq(['references/models/no-callbacks.md'])
    expect(summary.removed).to eq(['references/models/no-scopes.md'])
  end

  it 'checks the skill without writing it' do
    expect(generator.check.changes).to eq(['create SKILL.md', 'create references/models.md',
                                           'create references/models/no-callbacks.md'])
    expect(File.exist?(File.join(project_root, '.agents'))).to be(false)

    generator.generate

    expect(generator.check.changes).to be_empty
  end

  it 'shows the warnings of the catalog' do
    write_project_file('spec/rubyzen/models/aliased_spec.rb', "R = Rubyzen::Rule\n")

    expect(generator.generate.warnings).to contain_exactly(include('aliased_spec.rb:1'))
    expect(generator.check.warnings).to contain_exactly(include('aliased_spec.rb:1'))
  end

  it 'fails when no rule defines a Rubyzen::Rule' do
    File.delete(File.join(project_root, 'spec/rubyzen/models/no_callbacks_lint_spec.rb'))

    expect { generator.generate }.to raise_error(Rubyzen::Skills::Error, /found no Rubyzen::Rule/)
  end

  it 'does not touch the skill when a rule has a problem' do
    generator.generate
    write_project_file('spec/rubyzen/models/no_callbacks_lint_spec.rb', "Rubyzen::Rule.new(description: dynamic)\n")

    expect { generator.generate }.to raise_error(Rubyzen::Skills::Error, /must be a literal/)
    expect(project_files('.agents/skills/rubyzen')).to include('references/models/no-callbacks.md')
  end

  it 'reads the RSpec and the Minitest rules of the sample project' do
    root = File.expand_path('../../sample_project', __dir__)

    %w[spec test].each do |rules|
      config = Rubyzen::Skills::Config.load(start_dir: root, overrides: { rules: [rules], output: File.join(project_root, 'out', rules) })
      result = described_class.new(config).generate

      expect(result.catalog.entries.map(&:id)).to eq(['no-if-statements-in-controllers'])
      expect(result.catalog.files_without_rules).not_to be_empty
    end
  end
end
