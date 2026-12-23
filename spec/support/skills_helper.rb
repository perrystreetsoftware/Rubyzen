require 'tmpdir'
require 'fileutils'
require 'yaml'

# Builds throwaway projects with lint rules for the specs of Rubyzen::Skills.
module SkillsHelper
  # Creates a temporary project root (canonical path) for the example, removed afterwards.
  def project_root
    @project_root ||= File.realpath(Dir.mktmpdir('rubyzen-skills'))
  end

  def write_project_file(relative_path, content)
    path = File.join(project_root, relative_path)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, content)
    path
  end

  def read_project_file(relative_path)
    File.read(File.join(project_root, relative_path))
  end

  def project_files(directory)
    Dir.glob('**/*', base: File.join(project_root, directory))
       .select { |path| File.file?(File.join(project_root, directory, path)) }.sort
  end

  def write_config(skills)
    write_project_file('.rubyzen.yml', { 'skills' => skills }.to_yaml)
  end

  # A lint rule file with one keyword Rubyzen::Rule.
  def write_rule(relative_path, **sections)
    arguments = sections.map { |key, value| "#{key}: #{value.inspect}" }.join(', ')
    write_project_file(relative_path, <<~RUBY)
      RSpec.describe 'A rule' do
        let(:rule) { Rubyzen::Rule.new(#{arguments}) }
        it { expect([]).to zen_empty(rule:) }
      end
    RUBY
  end

  def load_config(**overrides)
    Rubyzen::Skills::Config.load(start_dir: project_root, overrides:)
  end
end

RSpec.configure do |config|
  config.include SkillsHelper, :skills
  config.after(:each, :skills) { FileUtils.rm_rf(@project_root) if @project_root }
end
