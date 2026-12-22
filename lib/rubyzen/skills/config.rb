require 'pathname'
require 'yaml'

module Rubyzen
  module Skills
    # The settings of the skill generator: the +skills+ section of +.rubyzen.yml+.
    #
    # Paths in the file are relative to the directory of the file. Paths given as overrides
    # (for example, from the command line) are relative to the current directory.
    #
    # @example
    #   config = Rubyzen::Skills::Config.load(overrides: { name: 'architecture' })
    #   config.skill_path #=> "/project/.agents/skills/architecture"
    class Config
      # The name of the configuration file.
      FILE_NAME = '.rubyzen.yml'

      # The default directory that holds the skill folder.
      DEFAULT_OUTPUT = '.agents/skills'

      # The default skill name, which is also the name of the skill folder.
      DEFAULT_NAME = 'rubyzen'

      # The agentskills.io name rules: 1-64 lowercase letters and digits, separated by single hyphens.
      NAME_FORMAT = /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/
      NAME_MAX_LENGTH = 64

      KEYS = %w[rules exclude output name categories].freeze

      # @return [String] the directory that contains the configuration file, or the current
      #   directory when there is no file. Links in the skill are relative to the files, not to it.
      attr_reader :root

      # @return [String, nil] the configuration file, or nil when the defaults apply
      attr_reader :file

      # @return [Array<String>] absolute paths of the directories that contain the lint rules
      attr_reader :rules_paths

      # @return [Array<String>] glob patterns of rule files that the generator does not read,
      #   relative to {#root}, e.g. +"spec/rubyzen/support/**/*.rb"+ for helpers that build rules
      #   dynamically
      attr_reader :exclude

      # @return [String] the absolute path of the directory that holds the skill folder
      attr_reader :output_path

      # @return [String] the skill name
      attr_reader :name

      # @return [Hash{String => String}] the description of each category
      attr_reader :categories

      # Finds and reads the configuration.
      #
      # @param file [String, nil] the configuration file; when nil, the method searches for
      #   +.rubyzen.yml+ in +start_dir+ and its parent directories
      # @param start_dir [String] the directory where the search starts
      # @param overrides [Hash{Symbol => Object}] +:rules+, +:output+, +:name+ values that replace the
      #   values of the file; relative paths are resolved against +start_dir+
      # @return [Config]
      # @raise [Rubyzen::Skills::Error] if the file is missing, cannot be parsed or has incorrect values
      def self.load(file: nil, start_dir: Dir.pwd, overrides: {})
        start_dir = File.expand_path(start_dir)
        if file
          file = File.expand_path(file, start_dir)
          raise Error, "the configuration file #{file} does not exist or is not a file" unless File.file?(file)
        else
          file = find(start_dir)
        end

        settings = file ? read(file) : {}
        root = File.realpath(file ? File.dirname(file) : start_dir)
        settings = resolve_paths(settings, root)
        settings = settings.merge(resolve_paths(stringify(overrides), start_dir))
        new(root:, file:, settings:)
      end

      # @param start_dir [String]
      # @return [String, nil] the nearest +.rubyzen.yml+ in +start_dir+ or a parent directory
      def self.find(start_dir)
        directory = File.expand_path(start_dir)
        loop do
          candidate = File.join(directory, FILE_NAME)
          return candidate if File.file?(candidate)

          parent = File.dirname(directory)
          return nil if parent == directory

          directory = parent
        end
      end

      # @param root [String] the base directory of the configuration
      # @param file [String, nil] the configuration file
      # @param settings [Hash{String => Object}] the +skills+ settings, with absolute paths
      def initialize(root:, file: nil, settings: {})
        @root = root
        @file = file
        unknown = settings.keys - KEYS
        problem("unknown key #{unknown.map { |key| "skills.#{key}" }.join(', ')} (use #{KEYS.join(', ')})") if unknown.any?

        @rules_paths = validated_rules(settings['rules'])
        @exclude = validated_exclude(settings['exclude'])
        @output_path = canonical(validated_string('output', settings['output']) || File.join(root, DEFAULT_OUTPUT))
        @name = validated_name(settings['name'].nil? ? DEFAULT_NAME : settings['name'])
        @categories = validated_categories(settings['categories'])
        freeze
      end

      # @return [String] the absolute path of the skill folder
      def skill_path
        File.join(output_path, name)
      end

      # @param path [String] an absolute path of a rule file
      # @return [Boolean] true when the file matches a pattern of {#exclude}
      def excluded?(path)
        relative = Pathname(path).relative_path_from(Pathname(root)).to_s
        exclude.any? { |pattern| File.fnmatch?(pattern, relative, File::FNM_PATHNAME | File::FNM_EXTGLOB) }
      end

      class << self
        private

        def read(file)
          data = YAML.safe_load(File.read(file), aliases: false)
          return {} if data.nil?
          raise Error, "#{file}: the file must contain a mapping, such as `skills: { rules: spec/rubyzen }`" unless data.is_a?(Hash)

          skills = data['skills']
          return {} if skills.nil?
          raise Error, "#{file}: `skills` must be a mapping" unless skills.is_a?(Hash)

          skills
        rescue Psych::Exception => e
          raise Error, "cannot parse #{file}: #{e.message}"
        rescue SystemCallError => e
          raise Error, "cannot read #{file}: #{e.message}"
        end

        def stringify(overrides)
          overrides.compact.to_h { |key, value| [key.to_s, value] }
        end

        def resolve_paths(settings, base)
          settings.to_h do |key, value|
            case key
            when 'rules' then [key, value.is_a?(Array) ? value.map { |path| expand(path, base) } : expand(value, base)]
            when 'output' then [key, expand(value, base)]
            else [key, value]
            end
          end
        end

        def expand(path, base)
          path.is_a?(String) && !path.strip.empty? ? File.expand_path(path, base) : path
        end
      end

      private

      def problem(message)
        raise Error, "#{file || 'configuration'}: #{message}"
      end

      # Resolves the symbolic links of the part of the path that exists (+/var+ is +/private/var+
      # on macOS), so that the relative links between the skill and the rule files are correct.
      def canonical(path)
        existing = path
        existing = File.dirname(existing) until File.exist?(existing) || File.dirname(existing) == existing
        return path unless File.exist?(existing)

        File.join(File.realpath(existing), path.delete_prefix(existing)).chomp('/')
      end

      def validated_rules(value)
        if value.nil?
          problem("set `skills.rules` to the directory of your lint rules, for example `rules: spec/rubyzen`")
        end

        paths = Array(value)
        unless paths.any? && paths.all? { |path| path.is_a?(String) && !path.strip.empty? }
          problem('`skills.rules` must be a directory or a list of directories')
        end

        paths.each { |path| problem("the rules directory #{path} does not exist") unless File.directory?(path) }
        paths = paths.uniq { |path| File.realpath(path) }
        paths.map { |path| File.realpath(path) }.combination(2).each do |one, other|
          inner, outer = [one, other].sort_by(&:length).reverse
          problem("the rules directories #{outer} and #{inner} overlap. Remove #{inner}.") if inner.start_with?("#{outer}/")
        end
        paths.freeze
      end

      def validated_exclude(value)
        patterns = Array(value)
        unless patterns.all? { |pattern| pattern.is_a?(String) && !pattern.strip.empty? }
          problem('`skills.exclude` must be a glob pattern or a list of glob patterns, such as `spec/rubyzen/support/**/*.rb`')
        end

        patterns.map { |pattern| Pathname(pattern.strip).cleanpath.to_s }.freeze
      end

      def validated_string(key, value)
        return nil if value.nil?
        problem("`skills.#{key}` must be a String") unless value.is_a?(String) && !value.strip.empty?

        value
      end

      def validated_name(value)
        name = value.is_a?(String) ? value : ''
        return name.freeze if name.length <= NAME_MAX_LENGTH && name.match?(NAME_FORMAT)

        problem("the skill name #{value.inspect} is not valid: use 1-#{NAME_MAX_LENGTH} lowercase letters " \
                'and digits, and separate words with single hyphens')
      end

      def validated_categories(value)
        return {}.freeze if value.nil?
        problem('`skills.categories` must be a mapping of category names to descriptions') unless value.is_a?(Hash)

        value.to_h do |category, description|
          unless category.is_a?(String)
            # YAML 1.1 reads `on:`, `yes:`, `no:` and `off:` as booleans, and `1:` as an Integer.
            hint = [true, false].include?(category) ? ' YAML reads on, off, yes and no as true or false.' : ''
            problem("the category #{category.inspect} is not a String.#{hint} Put the name in quotes, for example `\"on\":`")
          end
          unless category.match?(Rubyzen::Rule::CATEGORY_FORMAT)
            problem("the category #{category.inspect} is not valid: use lowercase letters and digits, " \
                    'and separate words with single hyphens or underscores')
          end
          unless description.is_a?(String) && !description.strip.empty?
            problem("the description of the category `#{category}` must be a String")
          end

          [category, description.split.join(' ')]
        end.freeze
      end
    end
  end
end
