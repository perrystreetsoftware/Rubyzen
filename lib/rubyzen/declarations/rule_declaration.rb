module Rubyzen
  module Declarations
    # Represents a +Rubyzen::Rule.new+ call in the source: the definition of a lint rule's
    # explanation, read without running the lint rule.
    #
    # The definition is read only when every section is a literal: a String (also a heredoc
    # without interpolation) or a Symbol. Any other value (a variable, a method call, an
    # interpolated String) cannot be known before the lint rule runs. Such a definition has
    # {#problems} and no sections. +rubyzen-skills+ reads rules this way to generate an agent skill,
    # and a lint rule about lint rules can use the same API.
    #
    # Both forms of {Rubyzen::Rule#initialize} are supported: keywords, and the block DSL with or
    # without a block parameter (+do |rule| rule.description '...' end+).
    #
    # @example
    #   rule = file.rules.first
    #   rule.id           #=> "no-if-statements-in-controllers"
    #   rule.description  #=> "Controllers do not contain if statements."
    #   rule.problems     #=> []
    #
    class RuleDeclaration
      include Rubyzen::Providers::FilePathProvider
      include Rubyzen::Providers::LineNumberProvider
      include Rubyzen::Providers::ClassNameProvider
      include Rubyzen::Providers::SourceCodeProvider

      # A reason why the definition cannot be read without running the lint rule.
      Problem = Struct.new(:line, :message) do
        # @return [String] e.g. +"line 12: `rationale` must be a literal String or Symbol ..."+
        def to_s
          "line #{line}: #{message}"
        end
      end

      # The keywords of {Rubyzen::Rule#initialize}, which are also the methods of the block DSL.
      SECTIONS = %i[description rationale fix_hint bad_example good_example id category disclosure].freeze

      # Block types whose body may use the builder through a parameter (+_1+ or +it+ included).
      BLOCK_TYPES = %i[block numblock itblock].freeze
      private_constant :BLOCK_TYPES

      # @return [RuboCop::AST::Node] the +Rubyzen::Rule.new+ send node, or its block node when
      #   the rule uses the block DSL
      attr_reader :node

      # @return [FileDeclaration]
      attr_reader :parent

      # Checks whether a send node constructs a +Rubyzen::Rule+ (+Rubyzen::Rule.new+ or
      # +::Rubyzen::Rule.new+).
      #
      # @param send_node [RuboCop::AST::SendNode] a +send+ or +csend+ node
      # @return [Boolean]
      def self.constructor?(send_node)
        receiver = send_node.receiver
        send_node.method?(:new) && !receiver.nil? && receiver.const_type? && receiver.const_name == 'Rubyzen::Rule'
      end

      # Derives the default id of a rule from the name of its file: the +_spec+ / +_test+ suffix,
      # a +_lint+ suffix before it and a +test_+ prefix are removed, and underscores become hyphens.
      #
      # @param file_path [String]
      # @return [String] e.g. +"no-if-statements-in-controllers"+ for
      #   +no_if_statements_in_controllers_lint_spec.rb+
      def self.derive_id(file_path)
        File.basename(file_path.to_s, '.rb').downcase
            .sub(/\Atest_/, '').sub(/_(?:spec|test)\z/, '').sub(/_lint\z/, '')
            .gsub(/[^a-z0-9]+/, '-').gsub(/\A-+|-+\z/, '')
      end

      # @param node [RuboCop::AST::Node] the send node, or its block node for the block DSL
      # @param parent [FileDeclaration] the file that contains the call
      def initialize(node, parent)
        @node = node
        @parent = parent
      end

      # The id that identifies the rule in a collection (+with_name+) and in the generated skill.
      #
      # @return [String] the explicit +id+, or the id derived from the file name (see {.derive_id})
      def name
        id
      end

      # @return [String] the explicit +id+ of the rule, or the id derived from the file name
      def id
        explicit_id || self.class.derive_id(file_path)
      end

      # The name of the class that contains the definition, for example the Minitest class of a
      # +RULE+ constant. The parent of a rule is its file, so this method replaces the
      # {Providers::ClassNameProvider} version, which would stop at the file and return nil.
      #
      # @return [String, nil] e.g. +"Architecture::NoIfsTest"+, or nil outside of a class
      def class_name
        class_node = node.each_ancestor(:class).first
        class_node && ClassDeclaration.new(class_node, parent).name
      end

      # @return [String, nil] the +id+ that the definition sets
      def explicit_id
        rule&.id
      end

      # @return [String, nil] the +category+ that the definition sets
      def category
        rule&.category
      end

      # @return [Symbol, nil] the disclosure of the rule (+:progressive+ when the definition sets
      #   none), or +nil+ when the definition has {#problems}
      def disclosure
        rule&.disclosure
      end

      # @return [String, nil] normalized as in {Rubyzen::Rule#description}
      def description
        rule&.description
      end

      # @return [String, nil] normalized as in {Rubyzen::Rule#rationale}
      def rationale
        rule&.rationale
      end

      # @return [String, nil] normalized as in {Rubyzen::Rule#fix_hint}
      def fix_hint
        rule&.fix_hint
      end

      # @return [String, nil] normalized as in {Rubyzen::Rule#bad_example}
      def bad_example
        rule&.bad_example
      end

      # @return [String, nil] normalized as in {Rubyzen::Rule#good_example}
      def good_example
        rule&.good_example
      end

      # Returns the reasons why the definition cannot be read without running the lint rule, or
      # why {Rubyzen::Rule} would reject it (for example, no description).
      #
      # @return [Array<Problem>] empty when the definition is complete and literal
      def problems
        analysis[:problems]
      end

      # @return [Boolean] true when the definition has no {#problems}
      def static?
        problems.empty?
      end

      # Builds the {Rubyzen::Rule} that the definition describes.
      #
      # @return [Rubyzen::Rule]
      # @raise [Rubyzen::Error] if the definition has {#problems}
      def to_rule
        rule || raise(Rubyzen::Error, "#{file_path}:#{problems.first.line}: #{problems.first.message}")
      end

      private

      def rule
        analysis[:rule]
      end

      def analysis
        @analysis ||= begin
          sections = {}
          problems = []
          read_arguments(sections, problems)
          read_block(sections, problems) if block?
          rule = build_rule(sections, problems) if problems.empty?
          { rule:, problems: problems.freeze }
        end
      end

      def build_rule(sections, problems)
        Rubyzen::Rule.new(**sections)
      rescue ArgumentError, EncodingError => e
        problems << Problem.new(line, e.message)
        nil
      end

      def block?
        BLOCK_TYPES.include?(node.type)
      end

      def send_node
        block? ? node.send_node : node
      end

      def read_arguments(sections, problems)
        arguments = send_node.arguments
        return if arguments.empty?

        if block? && !nil_keywords?(arguments)
          problems << Problem.new(line, 'Rubyzen::Rule takes its sections as keywords or in a block, not both')
          return
        end

        arguments.each do |argument|
          unless argument.hash_type? && !argument.braces?
            problems << Problem.new(argument.first_line, 'Rubyzen::Rule.new takes keywords only, not a Hash or other arguments')
            next
          end

          argument.children.each { |pair| read_pair(pair, sections, problems) }
        end
      end

      # Rubyzen::Rule accepts a block next to keywords that are all nil.
      def nil_keywords?(arguments)
        arguments.all? do |argument|
          argument.hash_type? && !argument.braces? &&
            argument.children.all? { |pair| pair.pair_type? && pair.value.nil_type? }
        end
      end

      def read_pair(pair, sections, problems)
        unless pair.pair_type?
          problems << Problem.new(pair.first_line, 'use literal keywords, not a keyword splat (**)')
          return
        end
        unless pair.key.sym_type?
          problems << Problem.new(pair.first_line, "use Symbol keywords such as `description:`, not #{pair.key.source}")
          return
        end

        read_section(pair.key.value, pair.value, sections, problems, at: pair)
      end

      def read_block(sections, problems)
        unless supported_parameters?
          return problems << Problem.new(line, 'give the Rubyzen::Rule block no parameter or one plain parameter, such as `|rule|`')
        end

        statements = node.body.nil? ? [] : (node.body.begin_type? ? node.body.children : [node.body])
        statements.each do |statement|
          if section_call?(statement)
            read_section(statement.method_name, statement.first_argument, sections, problems, at: statement)
          else
            problems << Problem.new(
              statement.first_line,
              "the Rubyzen::Rule block may contain only section calls with one literal argument, such as `description '...'`"
            )
          end
        end
      end

      def section_call?(statement)
        statement.send_type? && statement.arguments.size == 1 && builder_receiver?(statement.receiver)
      end

      # Rubyzen::Rule::Builder calls a block with exactly one parameter (+|rule|+, +_1+, +it+)
      # with the builder, so section calls go to that parameter. It evaluates any other block on
      # the builder (+instance_eval+), so section calls have no receiver or +self+, and a first
      # parameter is the builder too.
      def builder_receiver?(receiver)
        parameter = block_parameter
        return true if parameter && parameter_reference?(receiver, parameter)

        !one_parameter? && (receiver.nil? || receiver.self_type?)
      end

      def parameter_reference?(receiver, parameter)
        return false if receiver.nil?

        (receiver.lvar_type? && receiver.children.first == parameter) ||
          (parameter == :it && receiver.send_type? && receiver.receiver.nil? && receiver.method?(:it) && receiver.arguments.empty?)
      end

      # Plain (+|rule|+) and optional (+|rule = nil|+) parameters. Splats, keywords and
      # destructuring give the block another value than the builder, or no value at all.
      def supported_parameters?
        return true unless node.type == :block

        node.arguments.all? { |argument| argument.arg_type? || argument.optarg_type? }
      end

      def one_parameter?
        %i[numblock itblock].include?(node.type) || (node.arguments.size == 1 && node.arguments.first.arg_type?)
      end

      def block_parameter
        case node.type
        when :numblock then :_1
        when :itblock then :it
        else node.arguments.first&.name
        end
      end

      def read_section(name, value_node, sections, problems, at:)
        unless SECTIONS.include?(name)
          problems << Problem.new(at.first_line, "`#{name}` is not a section of Rubyzen::Rule (use #{SECTIONS.join(', ')})")
          return
        end

        found, value = literal(value_node)
        if found
          sections[name] = value
        else
          problems << Problem.new(
            value_node.first_line,
            "`#{name}` must be a literal String or Symbol (no interpolation, variable or method call), " \
            'so that it can be read without running the lint rule'
          )
        end
      end

      # @return [Array(Boolean, Object)] whether the node is a literal, and its value
      def literal(value_node)
        case value_node.type
        when :str then literal_string(value_node)
        when :sym, :int, :float then [true, value_node.value]
        when :true then [true, true]
        when :false then [true, false]
        when :nil then [true, nil]
        when :dstr then literal_parts(value_node)
        when :send then frozen_literal(value_node)
        when :begin then value_node.children.size == 1 ? literal(value_node.children.first) : [false, nil]
        else [false, nil]
        end
      end

      # +__FILE__+ is a String node, but its value at run time is the path that Ruby loaded.
      # A String with an incorrect byte sequence (+"\xff"+) cannot go into the skill.
      def literal_string(value_node)
        return [false, nil] if value_node.source == '__FILE__' || !value_node.value.valid_encoding?

        [true, value_node.value]
      end

      # A heredoc or a String continued over several lines (+'a' \ 'b'+) without interpolation.
      def literal_parts(value_node)
        parts = value_node.children.map { |child| literal(child) }
        return [false, nil] unless parts.all? { |found, value| found && value.is_a?(String) }

        [true, parts.map(&:last).join]
      end

      # +'text'.freeze+, +-'text'+ or +\+'text'+
      def frozen_literal(value_node)
        receiver = value_node.receiver
        string = receiver && %i[str dstr].include?(receiver.type)
        return [false, nil] unless string && value_node.arguments.empty? && %i[freeze -@ +@].any? { |method| value_node.method?(method) }

        literal(receiver)
      end
    end
  end
end
