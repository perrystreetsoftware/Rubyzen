require 'spec_helper'

RSpec.describe Rubyzen::Skills::Config, :skills do
  before { FileUtils.mkdir_p(File.join(project_root, 'spec/rubyzen')) }

  it 'reads the settings and resolves the paths against the directory of the file' do
    write_config('rules' => 'spec/rubyzen', 'output' => '.github/skills', 'name' => 'architecture',
                 'categories' => { 'controllers' => "Rules for controllers.\n Read them first." })
    nested = File.join(project_root, 'src/deep')
    FileUtils.mkdir_p(nested)

    config = described_class.load(start_dir: nested)

    expect(config.file).to eq(File.join(project_root, '.rubyzen.yml'))
    expect(config.root).to eq(project_root)
    expect(config.rules_paths).to eq([File.join(project_root, 'spec/rubyzen')])
    expect(config.skill_path).to eq(File.join(project_root, '.github/skills/architecture'))
    expect(config.categories).to eq('controllers' => 'Rules for controllers. Read them first.')
  end

  it 'uses the defaults for the output and the name' do
    write_config('rules' => 'spec/rubyzen')

    expect(load_config.skill_path).to eq(File.join(project_root, '.agents/skills/rubyzen'))
  end

  it 'matches rule files against the exclude patterns' do
    write_config('rules' => 'spec/rubyzen', 'exclude' => 'spec/rubyzen/support/**/*.rb')
    config = load_config

    expect(config.excluded?(File.join(project_root, 'spec/rubyzen/support/deep/builder.rb'))).to be(true)
    expect(config.excluded?(File.join(project_root, 'spec/rubyzen/models/x_spec.rb'))).to be(false)
  end

  it 'matches the exclude patterns relative to a configuration file in a subfolder' do
    write_project_file('config/skills.yml', { 'skills' => { 'rules' => '../spec/rubyzen', 'exclude' => './../spec/rubyzen/support/*.rb' } }.to_yaml)
    config = described_class.load(file: 'config/skills.yml', start_dir: project_root)

    expect(config.excluded?(File.join(project_root, 'spec/rubyzen/support/builder.rb'))).to be(true)
  end

  it 'accepts a list of rules directories' do
    FileUtils.mkdir_p(File.join(project_root, 'test/rubyzen'))
    write_config('rules' => ['spec/rubyzen', 'test/rubyzen'])

    expect(load_config.rules_paths).to eq(%w[spec/rubyzen test/rubyzen].map { |dir| File.join(project_root, dir) })
  end

  it 'lets overrides replace the file, relative to the start directory' do
    write_config('rules' => 'missing', 'name' => 'old')

    config = load_config(rules: ['spec/rubyzen'], output: 'out', name: 'new')

    expect(config.rules_paths).to eq([File.join(project_root, 'spec/rubyzen')])
    expect(config.skill_path).to eq(File.join(project_root, 'out/new'))
  end

  it 'works without a file when the overrides give the rules' do
    config = load_config(rules: ['spec/rubyzen'])

    expect(config.file).to be_nil
    expect(config.root).to eq(project_root)
  end

  it 'reads an explicit file' do
    write_project_file('config/skills.yml', { 'skills' => { 'rules' => '../spec/rubyzen' } }.to_yaml)

    config = described_class.load(file: 'config/skills.yml', start_dir: project_root)

    expect(config.rules_paths).to eq([File.join(project_root, 'spec/rubyzen')])
  end

  describe 'errors' do
    def error_for(skills)
      write_config(skills)
      expect { load_config }.to raise_error(Rubyzen::Skills::Error) { |error| return error.message }
    end

    it('requires the rules') { expect(error_for({})).to include('set `skills.rules`') }
    it('rejects a missing rules directory') { expect(error_for('rules' => 'nope')).to include('does not exist') }
    it('rejects an unknown key') { expect(error_for('rules' => 'spec/rubyzen', 'ouput' => 'x')).to include('unknown key skills.ouput') }
    it('rejects a skill name') { expect(error_for('rules' => 'spec/rubyzen', 'name' => 'Rubyzen Rules')).to include('skill name "Rubyzen Rules" is not valid') }
    it('rejects the skill name true') { expect(error_for('rules' => 'spec/rubyzen', 'name' => true)).to include('skill name true is not valid') }
    it('rejects the skill name false') { expect(error_for('rules' => 'spec/rubyzen', 'name' => false)).to include('skill name false is not valid') }
    it('rejects a long skill name') { expect(error_for('rules' => 'spec/rubyzen', 'name' => 'a' * 65)).to include('is not valid') }

    it 'rejects a category name' do
      expect(error_for('rules' => 'spec/rubyzen', 'categories' => { 'View Models' => 'x' })).to include('category "View Models"')
    end

    it 'rejects a category without a description' do
      expect(error_for('rules' => 'spec/rubyzen', 'categories' => { 'models' => nil })).to include('`models` must be a String')
    end

    it 'rejects a category that YAML reads as a boolean' do
      write_project_file('.rubyzen.yml', "skills:\n  rules: spec/rubyzen\n  categories:\n    on: Rules.\n")

      expect { load_config }.to raise_error(Rubyzen::Skills::Error, /category true is not a String.*in quotes/)
    end

    it 'rejects rules directories that overlap' do
      FileUtils.mkdir_p(File.join(project_root, 'spec/rubyzen/models'))

      expect(error_for('rules' => ['spec/rubyzen', 'spec/rubyzen/models'])).to include('overlap')
    end

    it 'rejects an exclude that is not a list of patterns' do
      expect(error_for('rules' => 'spec/rubyzen', 'exclude' => [1])).to include('`skills.exclude` must be a glob pattern')
    end

    it 'rejects an explicit file that is a directory' do
      expect { described_class.load(file: 'spec', start_dir: project_root) }.to raise_error(Rubyzen::Skills::Error, /is not a file/)
    end

    it 'rejects a file that is not YAML' do
      write_project_file('.rubyzen.yml', "skills: [\n")

      expect { load_config }.to raise_error(Rubyzen::Skills::Error, /cannot parse/)
    end

    it 'rejects a missing explicit file' do
      expect { described_class.load(file: 'nope.yml', start_dir: project_root) }.to raise_error(Rubyzen::Skills::Error, /does not exist/)
    end
  end
end
