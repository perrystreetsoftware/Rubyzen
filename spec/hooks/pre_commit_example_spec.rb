require 'spec_helper'
require 'open3'
require 'rbconfig'

# Runs hooks/pre-commit.example in a temporary git repository. A fake `bundle` command runs the
# rubyzen-skills of this checkout without Bundler, as an installed gem does, so the spec needs git
# but no bundle install in the repository.
RSpec.describe 'hooks/pre-commit.example', :skills do
  let(:rubyzen_root) { File.expand_path('../..', __dir__) }
  let(:fake_bin) { File.join(project_root, '.fake-bin') }
  let(:skill_dir) { '.agents/skills/rubyzen' }
  let(:rule_file) { 'spec/rubyzen/models/no_callbacks_lint_spec.rb' }

  def git(*args)
    output, status = Open3.capture2e(environment, 'git', *args, chdir: project_root)
    [output, status.exitstatus]
  end

  def git!(*args)
    output, status = git(*args)
    raise "git #{args.join(' ')} failed: #{output}" unless status.zero?

    output
  end

  def environment
    { 'PATH' => "#{fake_bin}:#{ENV.fetch('PATH')}", 'GIT_DIR' => nil, 'GIT_INDEX_FILE' => nil, 'GIT_WORK_TREE' => nil,
      'GIT_CONFIG_GLOBAL' => File::NULL, 'GIT_CONFIG_NOSYSTEM' => '1' }
  end

  def committed_files
    git!('show', '--name-only', '--format=', 'HEAD').split("\n")
  end

  before do
    skip 'git is not available' unless system('git --version', out: File::NULL, err: File::NULL)

    FileUtils.mkdir_p(fake_bin)
    File.write(File.join(fake_bin, 'bundle'), <<~SH)
      #!/bin/sh
      [ -n "$FAKE_BUNDLE_BROKEN" ] && exit 7
      shift 2
      exec env -u RUBYOPT -u BUNDLE_GEMFILE -u BUNDLER_SETUP -u BUNDLE_BIN_PATH GEM_PATH="#{Gem.path.join(File::PATH_SEPARATOR)}" \
        "#{RbConfig.ruby}" "#{File.join(rubyzen_root, 'exe/rubyzen-skills')}" "$@"
    SH
    File.chmod(0o755, File.join(fake_bin, 'bundle'))

    git!('init', '-q')
    git!('config', 'user.email', 'test@example.com')
    git!('config', 'user.name', 'Test')
    write_project_file('.gitignore', ".fake-bin/\n")
    write_project_file('Gemfile', "gem 'rubyzen-lint'\n")
    write_config('rules' => 'spec/rubyzen', 'categories' => { 'models' => 'Rules for models.' })
    write_rule(rule_file, description: 'Models have no callbacks.')
    hook = File.join(project_root, '.git/hooks/pre-commit')
    FileUtils.cp(File.join(rubyzen_root, 'hooks/pre-commit.example'), hook)
    File.chmod(0o755, hook)
    git!('add', '-A')
    git!('commit', '-q', '-m', 'base')
  end

  it 'adds the generated skill to the commit of a rule' do
    expect(git!('ls-files', skill_dir).split("\n"))
      .to eq(%W[#{skill_dir}/SKILL.md #{skill_dir}/references/models.md #{skill_dir}/references/models/no-callbacks.md])
  end

  it 'updates the skill from the staged version, not from the working tree' do
    write_rule(rule_file, description: 'Models have no after_save callbacks.')
    git!('add', rule_file)
    write_rule(rule_file, description: 'Not staged.')

    output = git!('commit', '-q', '-m', 'change')

    expect(committed_files).to include("#{skill_dir}/references/models.md")
    expect(read_project_file("#{skill_dir}/references/models.md")).to include('Models have no after_save callbacks.')
    expect(output).to include('changes that are not staged')
  end

  it 'removes the pages of a deleted rule' do
    write_rule('spec/rubyzen/models/no_scopes_lint_spec.rb', description: 'Models have no scopes.')
    git!('add', '-A')
    git!('commit', '-q', '-m', 'add')
    git!('rm', '-q', 'spec/rubyzen/models/no_scopes_lint_spec.rb')
    git!('commit', '-q', '-m', 'remove')

    expect(project_files(skill_dir)).not_to include('references/models/no-scopes.md')
  end

  it 'stops the commit when a rule cannot be read' do
    write_project_file(rule_file, "Rubyzen::Rule.new(description: text)\n")
    git!('add', rule_file)

    output, status = git('commit', '-q', '-m', 'broken')

    expect(status).to eq(1)
    expect(output).to include('must be a literal').and include('rubyzen-skills failed')
  end

  # The `../` components go up to the root folder from the repository and from the snapshot.
  { 'an absolute' => '', 'a relative' => '../' * 40 }.each do |kind, prefix|
    it "stops the commit when #{kind} symbolic link points out of the snapshot" do
      write_rule('shared/jobs/no_sleep_lint_spec.rb', description: 'Jobs do not sleep.')
      target = File.join(project_root, 'shared/jobs')
      target = prefix + target.delete_prefix('/') unless prefix.empty?
      File.symlink(target, File.join(project_root, 'spec/rubyzen/jobs'))
      git!('add', 'shared', 'spec')

      output, status = git('commit', '-q', '-m', 'link')

      expect(status).to eq(1)
      expect(output).to include('the symbolic link spec/rubyzen/jobs points out of the copied directories')
      expect(git!('diff', '--cached', '--name-only', '--', skill_dir)).to be_empty
    end
  end

  it 'follows a relative symbolic link inside the rules directory' do
    write_rule('spec/rubyzen/shared/no_sleep_lint_spec.rb', description: 'Jobs do not sleep.')
    File.symlink('shared', File.join(project_root, 'spec/rubyzen/jobs'))
    git!('add', 'spec')
    git!('commit', '-q', '-m', 'link')

    expect(committed_files).to include("#{skill_dir}/references/shared/no-sleep.md")
  end

  it 'stops the commit when it cannot copy every staged file, so that no page is lost' do
    write_rule('spec/rubyzen/models/no_scopes_lint_spec.rb', description: 'Models have no scopes.')
    git!('add', 'spec')
    git!('commit', '-q', '-m', 'add')
    blob = git!('rev-parse', 'HEAD:spec/rubyzen/models/no_scopes_lint_spec.rb').strip
    FileUtils.rm_f(File.join(project_root, '.git/objects', blob[0, 2], blob[2..]))
    write_rule(rule_file, description: 'Models have no after_save callbacks.')
    git!('add', rule_file)

    output, status = git('commit', '-q', '-m', 'change')

    expect(status).to eq(1)
    expect(output).to include('cannot copy the staged rule files')
    expect(project_files(skill_dir)).to include('references/models/no-scopes.md')
  end

  it 'stops a commit with paths, which uses a temporary index' do
    write_rule(rule_file, description: 'Models have no after_save callbacks.')

    output, status = git('commit', '-q', '-m', 'only', '--', rule_file)

    expect(status).to eq(1)
    expect(output).to include("'git commit <paths>' cannot include the skill files")
  end

  it 'does not replace a skill that a person wrote' do
    write_project_file("#{skill_dir}/SKILL.md", "---\nname: rubyzen\n---\nWritten by hand.\n")
    write_rule(rule_file, description: 'Models have no after_save callbacks.')
    git!('add', '-A')

    output, status = git('commit', '-q', '-m', 'hand')

    expect(status).to eq(1)
    expect(output).to include('has files that rubyzen-skills did not generate')
    expect(read_project_file("#{skill_dir}/SKILL.md")).to include('Written by hand.')
  end

  it 'does not replace a handwritten skill that mentions the generator' do
    write_project_file("#{skill_dir}/SKILL.md", "---\nname: rubyzen\n---\nNot Generated by rubyzen-skills.\n")
    write_rule(rule_file, description: 'Models have no after_save callbacks.')
    git!('add', '-A')

    output, status = git('commit', '-q', '-m', 'hand')

    expect(status).to eq(1)
    expect(output).to include('has files that rubyzen-skills did not generate')
    expect(read_project_file("#{skill_dir}/SKILL.md")).to include('Not Generated by rubyzen-skills.')
  end

  it 'generates the skill files when the rubyzen-lint version in Gemfile.lock changes' do
    File.delete(File.join(project_root, skill_dir, 'references/models.md'))
    git!('commit', '-q', '-a', '-m', 'lose a page', '--no-verify')
    write_project_file('Gemfile.lock', "    rubyzen-lint (0.6.0)\n")
    git!('add', 'Gemfile.lock')
    git!('commit', '-q', '-m', 'bump')

    expect(committed_files).to include("#{skill_dir}/references/models.md")
  end

  it 'ignores other changes in Gemfile.lock' do
    write_project_file('Gemfile.lock', "    rake (13.0.0)\n")
    git!('add', 'Gemfile.lock')
    git!('commit', '-q', '-m', 'rake')

    expect(committed_files).to eq(['Gemfile.lock'])
  end

  it 'warns and allows the commit when bundler cannot start rubyzen-skills' do
    write_rule(rule_file, description: 'Models have no after_save callbacks.')
    git!('add', rule_file)

    output, status = Open3.capture2e(environment.merge('FAKE_BUNDLE_BROKEN' => '1'), 'git', 'commit', '-q', '-m', 'x',
                                     chdir: project_root)

    expect(status.exitstatus).to eq(0)
    expect(output).to include("WARNING: 'bundle exec rubyzen-skills' cannot start")
    expect(committed_files).to eq([rule_file])
  end

  it 'stops the commit when the configuration does not match SKILL_DIR' do
    write_config('rules' => 'spec/rubyzen', 'name' => 'architecture')
    git!('add', '.rubyzen.yml')

    output, status = git('commit', '-q', '-m', 'rename')

    expect(status).to eq(1)
    expect(output).to include('Set SKILL_DIR to match the configuration')
  end

  it 'keeps hidden files in the skill folder out of the commit' do
    write_project_file("#{skill_dir}/.notes", 'My notes.')
    write_project_file("#{skill_dir}/.private/notes.md", 'More notes.')
    write_rule(rule_file, description: 'Models have no after_save callbacks.')
    git!('add', rule_file)
    git!('commit', '-q', '-m', 'change')

    expect(committed_files).to eq(%W[#{skill_dir}/references/models.md #{skill_dir}/references/models/no-callbacks.md #{rule_file}])
    expect(read_project_file("#{skill_dir}/.notes")).to eq('My notes.')
    expect(read_project_file("#{skill_dir}/.private/notes.md")).to eq('More notes.')
  end

  it 'does not commit changes in tracked hidden files of the skill folder' do
    write_project_file("#{skill_dir}/.notes", 'My notes.')
    write_project_file("#{skill_dir}/references/.private/notes.md", 'More notes.')
    git!('add', '-f', skill_dir)
    git!('commit', '-q', '-m', 'notes')
    write_project_file("#{skill_dir}/.notes", 'Not staged.')
    write_project_file("#{skill_dir}/references/.private/notes.md", 'Not staged.')
    write_rule('spec/rubyzen/models/no_scopes_lint_spec.rb', description: 'Models have no scopes.')
    git!('rm', '-q', rule_file)
    git!('add', 'spec')
    git!('commit', '-q', '-m', 'replace the rule')

    expect(committed_files).to include("#{skill_dir}/references/models/no-callbacks.md", "#{skill_dir}/references/models/no-scopes.md")
    expect(committed_files.grep(/notes/)).to be_empty
  end

  it 'stops the commit when it cannot copy the skill files' do
    write_project_file('.fake-bin/cp', "#!/bin/sh\necho 'cp: No space left on device' >&2\nexit 1\n")
    File.chmod(0o755, File.join(fake_bin, 'cp'))
    write_rule(rule_file, description: 'Models have no after_save callbacks.')
    git!('add', rule_file)

    output, status = git('commit', '-q', '-m', 'full disk')

    expect(status).to eq(1)
    expect(output).to include("cannot copy the skill files to #{skill_dir}")
    expect(git!('diff', '--cached', '--name-only').split("\n")).to eq([rule_file])
  end

  it 'warns and allows the commit when git ignores the skill folder' do
    git!('rm', '-q', '-r', '--cached', skill_dir)
    write_project_file('.gitignore', ".fake-bin/\n.agents/\n")
    git!('add', '.gitignore')
    write_rule(rule_file, description: 'Models have no after_save callbacks.')
    git!('add', rule_file)

    output = git!('commit', '-q', '-m', 'ignored')

    expect(output).to include("WARNING: git ignores #{skill_dir}")
    expect(git!('ls-files', skill_dir)).to be_empty
    expect(read_project_file("#{skill_dir}/references/models.md")).to include('Models have no after_save callbacks.')
  end

  it 'adds a new page when git tracks the skill but an ignore pattern matches the page' do
    write_project_file('.gitignore', ".fake-bin/\n.agents/\n")
    write_rule('spec/rubyzen/models/no_scopes_lint_spec.rb', description: 'Models have no scopes.')
    git!('add', '.gitignore', 'spec')
    git!('commit', '-q', '-m', 'add')

    expect(committed_files).to include("#{skill_dir}/references/models/no-scopes.md")
  end

  it 'does not delete files that git does not track' do
    git!('rm', '-q', '-r', skill_dir)
    git!('commit', '-q', '-m', 'remove the skill')
    write_project_file("#{skill_dir}/notes.md", 'My notes.')
    write_rule(rule_file, description: 'Models have no after_save callbacks.')
    git!('add', rule_file)

    output, status = git('commit', '-q', '-m', 'change')

    expect(status).to eq(1)
    expect(output).to include('has files that rubyzen-skills did not generate')
    expect(read_project_file("#{skill_dir}/notes.md")).to eq('My notes.')
  end

  it 'does nothing for a commit without rule changes' do
    write_project_file('README.md', "# Project\n")
    git!('add', 'README.md')
    git!('commit', '-q', '-m', 'docs')

    expect(committed_files).to eq(['README.md'])
  end
end
