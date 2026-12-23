require 'pathname'

module Rubyzen
  module Skills
    # The lint rules of a project, read from the rule files without running them.
    #
    # Every rule gets an id, a category and a disclosure:
    #
    # * the id is the +id+ of the rule, or derived from the file name
    #   ({Declarations::RuleDeclaration.derive_id});
    # * the category is the +category+ of the rule, or the first folder of the rule file below
    #   the rules directory (+spec/rubyzen/controllers/x_spec.rb+ has the category +controllers+);
    # * the disclosure is the +disclosure+ of the rule, or +:progressive+.
    #
    # @example
    #   catalog = Rubyzen::Skills::Catalog.load(config)
    #   catalog.layers                       #=> ["controllers", "repos"]
    #   catalog.progressive_in('controllers') #=> [#<struct Rubyzen::Skills::Catalog::Entry ...>]
    class Catalog
      # One rule of the catalog.
      Entry = Struct.new(:id, :category, :disclosure, :rule, :file_path, :line, keyword_init: true) do
        # @return [String] the one-line statement of the rule
        def description
          rule.description
        end
      end

      # The file names of lint rules (+*_spec.rb+, +*_test.rb+, +test_*.rb+). Other Ruby files in
      # the rules directory (helpers, shared contexts) are not counted as lint rules without a Rule.
      LINT_FILE = /(?:_spec|_test)\.rb\z|\Atest_.*\.rb\z/
      # Helper files such as +spec_helper.rb+ and +test_helper.rb+.
      HELPER_FILE = /_helper\.rb\z/

      # @return [Array<Entry>] every rule, sorted by id
      attr_reader :entries

      # @return [Array<String>] the lint rule files that define no +Rubyzen::Rule+, relative to
      #   the configuration root. The skill does not include them.
      attr_reader :files_without_rules

      # @return [Array<String>] the places that may define a rule which the catalog does not have,
      #   because the code does not call +Rubyzen::Rule.new+ by its full name
      attr_reader :warnings

      # Reads every +Rubyzen::Rule.new+ definition in the rules directories.
      #
      # @param config [Config]
      # @return [Catalog]
      # @raise [Rubyzen::Skills::Error] if a rule file cannot be parsed, a definition is not
      #   literal, two rules have the same id, or a category is missing or ambiguous. The message
      #   lists every problem with its location.
      def self.load(config)
        Loader.new(config).load
      end

      # @param entries [Array<Entry>]
      # @param files_without_rules [Array<String>]
      # @param warnings [Array<String>]
      def initialize(entries, files_without_rules: [], warnings: [])
        @entries = entries.sort_by(&:id).freeze
        @files_without_rules = files_without_rules.sort.freeze
        @warnings = warnings.dup.freeze
        freeze
      end

      # @return [Array<Entry>] the rules that the skill shows on its first page
      def upfront
        entries.select { |entry| entry.disclosure == :upfront }
      end

      # @return [Array<Entry>] the rules that the skill does not show
      def deferred
        entries.select { |entry| entry.disclosure == :deferred }
      end

      # @param category [String]
      # @return [Array<Entry>] the rules that the skill lists in the file of the category
      def progressive_in(category)
        entries.select { |entry| entry.disclosure == :progressive && entry.category == category }
      end

      # @return [Array<String>] the categories that have progressive rules, sorted
      def layers
        entries.select { |entry| entry.disclosure == :progressive }.map(&:category).uniq.sort
      end

      # Reads the rule files of a configuration and collects every problem before it fails.
      class Loader
        # @param config [Config]
        def initialize(config)
          @config = config
          @problems = []
          @entries = []
          @files_without_rules = []
          @warnings = []
        end

        # @return [Catalog]
        # @raise [Rubyzen::Skills::Error]
        def load
          @config.rules_paths.each do |rules_path|
            rule_files(rules_path).each { |file| read_file(file, rules_path) }
          end
          check_duplicate_ids
          check_category_spellings
          raise Error, "cannot generate the skill files:\n#{@problems.map { |problem| "  #{problem}" }.join("\n")}" if @problems.any?

          Catalog.new(@entries, files_without_rules: @files_without_rules, warnings: @warnings)
        end

        private

        # Every Ruby file below the directory, also in symbolically linked folders (which
        # +Dir.glob('**')+ does not enter), except the excluded files.
        def rule_files(rules_path)
          ruby_files(rules_path, {}).sort
        end

        def ruby_files(directory, visited)
          real = File.realpath(directory)
          return [] if visited[real]

          visited[real] = true
          # Names that start with a dot are hidden files, e.g. the ._x_spec.rb files of macOS.
          # UTF-8 names, also when the locale is not UTF-8 (for example, a git client without LANG).
          names = Dir.children(directory, encoding: Encoding::UTF_8).reject { |name| name.start_with?('.') }.sort
          names.flat_map do |name|
            path = File.join(directory, name)
            if @config.excluded?(path) || link_into_rules?(path)
              []
            elsif File.directory?(path)
              ruby_files(path, visited)
            elsif name.end_with?('.rb') && File.file?(path)
              [path]
            else
              check_link(path)
              []
            end
          end
        rescue SystemCallError => e
          @problems << "#{relative(directory)}: cannot read the folder: #{e.message}"
          []
        end

        # A link to a file or folder inside a rules directory: the generator reads the target at
        # its real place, so the link would only give its rules another category or a duplicate id.
        def link_into_rules?(path)
          return false unless File.symlink?(path) && File.exist?(path)

          target = File.realpath(path)
          @config.rules_paths.map { |rules_path| File.realpath(rules_path) }
                 .any? { |rules_path| target == rules_path || target.start_with?("#{rules_path}/") }
        end

        # A link to a missing target (for example, outside a snapshot of the repository) would
        # drop its rules from the skill without a message.
        def check_link(path)
          return unless File.symlink?(path) && !File.exist?(path)

          @problems << "#{relative(path)}: the symbolic link points to #{File.readlink(path)}, which does not exist"
        end

        def read_file(file, rules_path)
          source = File.read(file, encoding: 'UTF-8')
          unless source.valid_encoding?
            # A file that is not read would lose its rules, and the writer would remove their pages.
            return @problems << "#{relative(file)}: the file is not valid UTF-8"
          end

          processed = RuboCop::AST::ProcessedSource.new(source, RUBY_VERSION.to_f, file)
          unless processed.valid_syntax?
            diagnostic = processed.diagnostics.find { |d| %i[error fatal].include?(d.level) }
            location = diagnostic ? "#{relative(file)}:#{diagnostic.location.line}" : relative(file)
            return @problems << "#{location}: syntax error: #{diagnostic&.message || 'cannot parse the file'}"
          end

          warn_about_indirect_rules(processed.ast, file) if processed.ast
          rules = processed.ast ? Declarations::FileDeclaration.new(file, processed.ast).rules : []
          @files_without_rules << relative(file) if rules.empty? && lint_file?(file)
          rules.each { |declaration| add(declaration, file, rules_path) }
        rescue SystemCallError => e
          @problems << "#{relative(file)}: cannot read the file: #{e.message}"
        end

        # A rule that the code creates through another name (+Rule.new+, or +R.new+ after
        # +R = Rubyzen::Rule+) is not read. Without a warning, its page would disappear silently.
        def warn_about_indirect_rules(ast, file)
          ast.each_node(:const).select { |const| indirect_rule?(const) }.each do |const|
            code = const.const_name == 'Rule' ? 'Rule.new' : const.parent.source.lines.first.strip
            @warnings << "#{relative(file)}:#{const.first_line}: the skill does not include rules that `#{code}` creates. " \
                         'Call `Rubyzen::Rule.new` with its full name.'
          end
        end

        # True for the receiver of +Rule.new+, and for a +Rubyzen::Rule+ that the code assigns,
        # returns or inherits from. An argument, such as +is_a?(Rubyzen::Rule)+, creates no rule.
        def indirect_rule?(const)
          parent = const.parent
          return false if parent.nil?

          case const.const_name
          when 'Rule' then parent.call_type? && parent.receiver.equal?(const) && parent.method?(:new)
          when 'Rubyzen::Rule' then !parent.call_type? && !parent.const_type?
          else false
          end
        end

        def add(declaration, file, rules_path)
          if declaration.problems.any?
            declaration.problems.each { |problem| @problems << "#{relative(file)}:#{problem.line}: #{problem.message}" }
            return
          end

          folder = first_folder(file, rules_path)
          category = declaration.category || (folder if folder&.match?(Rubyzen::Rule::CATEGORY_FORMAT))
          location = "#{relative(file)}:#{declaration.line}"
          return @problems << "#{location}: the rule id derived from the file name is empty. Set `id` in the rule." if declaration.id.empty?

          # Only a progressive rule needs a category: the skill lists it in the file of its layer.
          if category.nil? && declaration.disclosure == :progressive
            reason = folder ? "the folder name #{folder.inspect} cannot be a category" : 'the rule has no category'
            return @problems << "#{location}: #{reason}. Set `category` in the rule, " \
                                "or move the file into a folder of #{relative(rules_path)} with a valid name."
          end

          @entries << Entry.new(id: declaration.id, category:, disclosure: declaration.disclosure,
                                rule: declaration.to_rule, file_path: file, line: declaration.line)
        end

        def lint_file?(file)
          name = File.basename(file)
          name.match?(LINT_FILE) && !name.match?(HELPER_FILE)
        end

        # The first folder of the file below the rules directory, or nil for a file at the top.
        def first_folder(file, rules_path)
          Pathname(file).relative_path_from(Pathname(rules_path)).each_filename.to_a[0...-1].first
        end

        def check_duplicate_ids
          @entries.group_by(&:id).each do |id, entries|
            next if entries.size == 1

            locations = entries.map { |entry| "#{relative(entry.file_path)}:#{entry.line}" }
            @problems << "#{locations.first}: the rule id #{id.inspect} is also used at #{locations.drop(1).join(', ')}. " \
                         'Set a different `id` in all of these rules except one.'
          end
        end

        # Two spellings of one layer ("failure_codes" and "failure-codes") would split its rules
        # into two files.
        def check_category_spellings
          names = (@entries.map(&:category) + @config.categories.keys).compact.uniq
          names.group_by { |name| name.delete('-_') }.each_value do |spellings|
            next if spellings.size == 1

            @problems << "the categories #{spellings.sort.map(&:inspect).join(' and ')} are spellings of one category. " \
                         'Use one spelling.'
          end
        end

        def relative(path)
          Pathname(path).relative_path_from(Pathname(@config.root)).to_s
        end
      end
    end
  end
end
