require 'spec_helper'
require 'stringio'
require 'open3'
require 'rbconfig'

RSpec.describe Rubyzen::Skills::CommandLine, :skills do
  let(:out) { StringIO.new }
  let(:err) { StringIO.new }

  def run(*argv)
    described_class.new(argv, out:, err:, start_dir: project_root).run
  end

  before do
    write_config('rules' => 'spec/rubyzen')
    write_rule('spec/rubyzen/models/no_callbacks_lint_spec.rb', description: 'Models have no callbacks.')
    write_project_file('spec/rubyzen/models/legacy_lint_spec.rb', "RSpec.describe('Legacy') {}\n")
  end

  it 'generates the skill and prints a summary' do
    expect(run).to eq(0)
    expect(out.string).to eq('rubyzen-skills: 1 rule (0 upfront, 0 deferred) in 1 layer; 1 lint rule file without a ' \
                             "Rubyzen::Rule -> .agents/skills/rubyzen/ (3 written, 0 unchanged, 0 removed)\n")
    expect(err.string).to eq("rubyzen-skills: warning: the category `models` has no description. " \
                             "Add it to `skills.categories` in .rubyzen.yml.\n")
  end

  it 'prints only warnings and errors with --quiet' do
    expect(run('--quiet')).to eq(0)
    expect(out.string).to be_empty
  end

  it 'exits with 1 from --check when the skill files are out of date' do
    expect(run('--check')).to eq(1)
    expect(err.string).to include("the skill files in .agents/skills/rubyzen/ are out of date:\n  create SKILL.md")
    expect(err.string).to include('Run `bundle exec rubyzen-skills`. Then commit the changed files.')
    expect(err.string).to include('If the base branch changed the rules, merge it first.')
  end

  it 'exits with 0 from --check when the skill files are up to date' do
    run

    expect(run('--check')).to eq(0)
    expect(out.string).to include('The skill files in .agents/skills/rubyzen/ are up to date.')
  end

  it 'applies the overrides' do
    expect(run('--output', 'out', '--name', 'architecture')).to eq(0)
    expect(project_files('out/architecture')).to include('SKILL.md')
  end

  it 'exits with 1 and prints the error when the generation fails' do
    expect(run('--name', 'Bad Name')).to eq(1)
    expect(err.string).to start_with('rubyzen-skills: error: ')
  end

  it 'exits with 2 for an unknown option or argument' do
    expect(run('--nope')).to eq(2)
    expect(run('extra')).to eq(2)
    expect(err.string).to include('Usage: rubyzen-skills')
  end

  it 'reads UTF-8 file names when the locale is not UTF-8' do
    write_rule('spec/rubyzen/models/règle_spec.rb', description: 'Une règle.')
    exe = File.expand_path('../../exe/rubyzen-skills', __dir__)

    output, status = Open3.capture2e({ 'LANG' => nil, 'LC_ALL' => nil, 'LC_CTYPE' => nil },
                                     RbConfig.ruby, exe, '--quiet', chdir: project_root)

    expect(status.exitstatus).to eq(0), output
    expect(project_files('.agents/skills/rubyzen')).to include('references/models/r-gle.md')
  end

  it 'prints the help and the version' do
    expect(run('--help')).to eq(0)
    expect(run('--version')).to eq(0)
    expect(out.string).to include('--check').and include(Rubyzen::VERSION)
  end
end
