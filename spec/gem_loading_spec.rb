require 'spec_helper'
require 'open3'
require 'rbconfig'

# Under Bundler, the gemspec loads version.rb and so defines the Rubyzen module before lib/rubyzen.
# An installed gem (for example `rubyzen-skills` after `gem install`) runs without Bundler, so these
# examples start Ruby without it.
RSpec.describe 'Loading Rubyzen without Bundler' do
  let(:root) { File.expand_path('..', __dir__) }
  let(:environment) do
    { 'RUBYOPT' => nil, 'BUNDLE_GEMFILE' => nil, 'BUNDLER_SETUP' => nil, 'BUNDLE_BIN_PATH' => nil,
      'GEM_PATH' => Gem.path.join(File::PATH_SEPARATOR) }
  end

  def run_ruby(*arguments)
    output, status = Open3.capture2e(environment, RbConfig.ruby, *arguments, chdir: root)
    [output.lines.reject { |line| line.start_with?('WARN') || line.start_with?(' ') }.join, status.exitstatus]
  end

  it 'runs rubyzen-skills' do
    output, status = run_ruby('exe/rubyzen-skills', '--version')

    expect([output.strip, status]).to eq([Rubyzen::VERSION, 0])
  end

  it 'eager loads every autoloaded constant' do
    script = 'require "rubyzen"; Zeitwerk::Registry.loaders.each { |loader| loader.eager_load if loader.tag == "rubyzen" }; ' \
             'puts Rubyzen::Skills::CommandLine, Rubyzen::VERSION'

    output, status = run_ruby('-Ilib', '-e', script)

    expect(status).to eq(0), output
    expect(output).to include('Rubyzen::Skills::CommandLine', Rubyzen::VERSION)
  end
end
