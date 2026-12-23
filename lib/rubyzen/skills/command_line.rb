require 'optparse'
require 'pathname'

module Rubyzen
  module Skills
    # The +rubyzen-skills+ command.
    #
    #   bundle exec rubyzen-skills            # generates the skill files
    #   bundle exec rubyzen-skills --check    # exits with 1 when the skill files are out of date
    #
    # Exit status: 0 on success, 1 when the generation fails or +--check+ finds differences,
    # 2 for an incorrect command line.
    class CommandLine
      # @param argv [Array<String>]
      # @param out [IO] receives the summary
      # @param err [IO] receives warnings and errors
      # @param start_dir [String] the directory where the search for +.rubyzen.yml+ starts
      def initialize(argv, out: $stdout, err: $stderr, start_dir: Dir.pwd)
        @argv = argv.dup
        @out = out
        @err = err
        @start_dir = start_dir
        @overrides = {}
        @check = false
        @quiet = false
      end

      # @return [Integer] the exit status
      def run
        return 0 if parse_options == :exit

        config = Config.load(file: @config_file, start_dir: @start_dir, overrides: @overrides)
        generator = Generator.new(config)
        @check ? check(generator) : generate(generator)
      rescue OptionParser::ParseError => e
        @err.puts "rubyzen-skills: #{e.message}"
        @err.puts parser.banner
        2
      rescue Error => e
        @err.puts "rubyzen-skills: error: #{e.message}"
        1
      end

      private

      def parse_options
        parser.parse!(@argv)
        raise OptionParser::InvalidArgument, @argv.join(' ') if @argv.any?

        @exit
      end

      def parser
        @parser ||= OptionParser.new do |options|
          options.banner = 'Usage: rubyzen-skills [--check] [--config FILE] [--rules DIR] [--output DIR] [--name NAME]'
          options.separator ''
          options.separator 'Generates an agent skill from the Rubyzen::Rule definitions of the lint rules.'
          options.separator "It reads the rule files without running them. Settings come from #{Config::FILE_NAME}."
          options.separator ''
          options.on('--check', 'Change nothing. Exit with 1 when the skill files are out of date (for CI).') { @check = true }
          options.on('-c', '--config FILE', "The configuration file (default: the nearest #{Config::FILE_NAME})") do |file|
            @config_file = file
          end
          options.on('--rules DIR', 'The directory of the lint rules. Repeat it for more directories.') do |dir|
            (@overrides[:rules] ||= []) << dir
          end
          options.on('-o', '--output DIR', "The directory that holds the skill folder (default: #{Config::DEFAULT_OUTPUT})") do |dir|
            @overrides[:output] = dir
          end
          options.on('--name NAME', "The skill name and folder name (default: #{Config::DEFAULT_NAME})") do |name|
            @overrides[:name] = name
          end
          options.on('-q', '--quiet', 'Show only warnings and errors.') { @quiet = true }
          options.on('-v', '--version', 'Show the Rubyzen version.') do
            @out.puts Rubyzen::VERSION
            @exit = :exit
          end
          options.on('-h', '--help', 'Show this help.') do
            @out.puts options
            @exit = :exit
          end
        end
      end

      def generate(generator)
        result = generator.generate
        show_warnings(result)
        summary = result.summary
        say "rubyzen-skills: #{counts(result)} -> #{relative(generator.config.skill_path)}/ " \
            "(#{summary.written.size} written, #{summary.unchanged.size} unchanged, #{summary.removed.size} removed)"
        0
      end

      def check(generator)
        result = generator.check
        show_warnings(result)
        if result.changes.empty?
          say "rubyzen-skills: #{counts(result)}. The skill files in #{relative(generator.config.skill_path)}/ are up to date."
          return 0
        end

        @err.puts "rubyzen-skills: the skill files in #{relative(generator.config.skill_path)}/ are out of date:"
        result.changes.each { |change| @err.puts "  #{change}" }
        @err.puts 'Run `bundle exec rubyzen-skills`. Then commit the changed files.'
        @err.puts 'In a pull request, CI checks the merge with the base branch. If the base branch changed the rules, merge it first.'
        1
      end

      def counts(result)
        catalog = result.catalog
        text = "#{plural(catalog.entries.size, 'rule')} (#{catalog.upfront.size} upfront, " \
               "#{catalog.deferred.size} deferred) in #{plural(catalog.layers.size, 'layer')}"
        missing = catalog.files_without_rules.size
        missing.zero? ? text : "#{text}; #{plural(missing, 'lint rule file')} without a Rubyzen::Rule"
      end

      def plural(count, noun)
        "#{count} #{noun}#{count == 1 ? '' : 's'}"
      end

      def show_warnings(result)
        result.warnings.each { |warning| @err.puts "rubyzen-skills: warning: #{warning}" }
      end

      def say(message)
        @out.puts message unless @quiet
      end

      # The path relative to the current directory, or the absolute path when it is outside of it.
      def relative(path)
        relative = Pathname(path).relative_path_from(Pathname(File.realpath(@start_dir))).to_s
        relative.start_with?('..') ? path : relative
      rescue ArgumentError, SystemCallError
        path
      end
    end
  end
end
