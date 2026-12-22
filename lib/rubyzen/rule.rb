module Rubyzen
  # Describes an architectural lint rule: what it requires, why, and how to fix a violation.
  #
  # Pass a +Rule+ to any Rubyzen matcher (+rule:+) or assertion (+rule:+) and the failure
  # message explains the rule instead of just listing the violations. This gives whoever reads
  # the failure — a developer or an AI agent — the context needed to fix the code rather than
  # to silence the rule.
  #
  # Define the sections in a block (see {Builder}) or pass them as keywords. Only +description+
  # is required; the other sections are omitted from the message when +nil+.
  #
  # The +id+, +category+ and +disclosure+ values do not change how the rule is enforced. They
  # tell +rubyzen-skills+ where to show the rule in the agent skill that it generates from the
  # lint rules (see {Rubyzen::Skills}).
  #
  # @example Defining a rule with the block DSL and attaching it to an RSpec matcher
  #   let(:rule) do
  #     Rubyzen::Rule.new do
  #       description 'Controllers do not contain if statements.'
  #       rationale <<~TEXT
  #         Controllers only orchestrate; branching is business logic in the wrong layer.
  #       TEXT
  #       fix_hint 'Move the condition into a Service step and return a Failure.'
  #       bad_example <<~RUBY
  #         return error(:forbidden) if profile.banned?
  #       RUBY
  #       good_example <<~RUBY
  #         Services::Profiles::Update.new.call(profile:)
  #       RUBY
  #     end
  #   end
  #
  #   it 'has no if statements' do
  #     expect(controllers.all_methods.if_statements).to zen_empty(rule:)
  #   end
  #
  # @example Defining a short rule with keywords and attaching it to a Minitest assertion
  #   RULE = Rubyzen::Rule.new(description: 'Controllers do not contain if statements.')
  #
  #   assert_zen_empty(controllers.all_methods.if_statements, rule: RULE)
  #
  class Rule
    # When agents must learn a rule. The value changes only the generated skill, not the enforcement.
    #
    # * +:upfront+ — the rule applies to almost every task. The skill shows it on its first page.
    # * +:progressive+ — the rule applies to one layer. The skill lists it in the file of that
    #   layer. This is the default.
    # * +:deferred+ — the skill does not show the rule. The test failure explains the fix.
    DISCLOSURES = %i[upfront progressive deferred].freeze

    # The disclosure of a rule that does not set one.
    DEFAULT_DISCLOSURE = :progressive

    # Lowercase letters and digits in words, separated by single hyphens: +no-if-in-controllers+.
    ID_FORMAT = /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/

    # Lowercase letters and digits in words, separated by single hyphens or underscores:
    # +controllers+, +failure_codes+.
    CATEGORY_FORMAT = /\A[a-z0-9]+(?:[-_][a-z0-9]+)*\z/

    # @return [String, nil] the stable identifier of the rule, e.g. +"no-if-in-controllers"+.
    #   When +nil+, +rubyzen-skills+ derives it from the name of the file that defines the rule.
    attr_reader :id

    # @return [String, nil] the layer of the rule, e.g. +"controllers"+. When +nil+,
    #   +rubyzen-skills+ uses the folder of the rule file below the rules directory.
    attr_reader :category

    # @return [Symbol] when agents must learn the rule: one of {DISCLOSURES}
    attr_reader :disclosure

    # @return [String] one-line statement of what the rule requires
    attr_reader :description

    # @return [String, nil] why the rule exists — the architectural reasoning
    attr_reader :rationale

    # @return [String, nil] how to bring violating code into compliance
    attr_reader :fix_hint

    # @return [String, nil] a short snippet that violates the rule
    attr_reader :bad_example

    # @return [String, nil] a short snippet that satisfies the rule
    attr_reader :good_example

    # @param description [String] one-line statement of what the rule requires
    # @param rationale [String, nil] why the rule exists
    # @param fix_hint [String, nil] how to fix a violation
    # @param bad_example [String, nil] a snippet that violates the rule
    # @param good_example [String, nil] a snippet that satisfies the rule
    # @param id [String, nil] the stable identifier of the rule (see {#id})
    # @param category [String, Symbol, nil] the layer of the rule (see {#category})
    # @param disclosure [Symbol, String, nil] when agents must learn the rule: one of {DISCLOSURES}
    # @yield the block DSL, evaluated by a {Builder}; use it instead of the keywords
    # @yieldparam builder [Builder] passed when the block declares a parameter
    # @raise [ArgumentError] if +description+ is blank, if both keywords and a block are given,
    #   or if +id+, +category+ or +disclosure+ has an incorrect format
    def initialize(description: nil, rationale: nil, fix_hint: nil, bad_example: nil, good_example: nil,
                   id: nil, category: nil, disclosure: nil, &definition)
      sections = { description:, rationale:, fix_hint:, bad_example:, good_example:, id:, category:, disclosure: }
      if definition
        raise ArgumentError, 'Rubyzen::Rule takes its sections as keywords or in a block, not both' if sections.values.any?

        sections = Builder.build(&definition)
      end

      @description = normalize_text(sections[:description])
      raise ArgumentError, 'Rubyzen::Rule requires a description' unless @description

      @rationale = normalize_text(sections[:rationale])
      @fix_hint = normalize_text(sections[:fix_hint])
      @bad_example = normalize_code(sections[:bad_example])
      @good_example = normalize_code(sections[:good_example])
      @id = validated(:id, normalize_text(sections[:id]), ID_FORMAT)
      @category = validated(:category, normalize_text(sections[:category]), CATEGORY_FORMAT)
      @disclosure = validated_disclosure(sections[:disclosure])
      freeze
    end

    # Returns the human-readable failure text: the description followed by every
    # provided section, separated by blank lines.
    #
    # @return [String]
    #
    # @example
    #   rule.message
    #   #=> "RULE: Controllers do not contain if statements.\n\nWHY: ...\n\nHOW TO FIX: ..."
    def message
      [
        "RULE: #{description}",
        rationale && "WHY: #{rationale}",
        fix_hint && "HOW TO FIX: #{fix_hint}",
        bad_example && "BAD:\n#{bad_example}",
        good_example && "GOOD:\n#{good_example}"
      ].compact.join("\n\n")
    end
    alias to_s message

    private

    def validated(section, value, format)
      return value if value.nil? || value.match?(format)

      raise ArgumentError, "Rubyzen::Rule #{section} #{value.inspect} is not valid: " \
                           'use lowercase letters and digits, and separate words with single hyphens' \
                           "#{section == :category ? ' or underscores' : ''}"
    end

    def validated_disclosure(value)
      return DEFAULT_DISCLOSURE if value.nil? || value.to_s.strip.empty?

      disclosure = value.to_s.strip.to_sym
      return disclosure if DISCLOSURES.include?(disclosure)

      raise ArgumentError, "Rubyzen::Rule disclosure #{value.inspect} is not valid: " \
                           "use one of #{DISCLOSURES.map(&:inspect).join(', ')}"
    end

    def normalize_text(value)
      text = value.to_s.strip
      text.empty? ? nil : text
    end

    # Keeps the indentation of code snippets and only drops surrounding blank lines,
    # so heredoc examples render as written.
    def normalize_code(value)
      code = value.to_s.sub(/\A(\s*\n)+/, '').rstrip
      code.empty? ? nil : code
    end

    # The block DSL of {Rule#initialize}: one method per section. The block is evaluated
    # with the builder as +self+, or receives it as a parameter (+do |rule| ... end+) when the
    # block needs to reach methods of the surrounding scope. Calling a method again replaces
    # the earlier value.
    #
    # @example
    #   Rubyzen::Rule.new do
    #     description 'Jobs are namespaced in the Jobs module.'
    #     fix_hint 'Wrap the class in `module Jobs`.'
    #   end
    class Builder
      # Evaluates a rule definition block.
      #
      # @return [Hash{Symbol => String}] the sections that the block defined
      def self.build(&definition)
        builder = new
        definition.arity == 1 ? definition.call(builder) : builder.instance_eval(&definition)
        builder.sections
      end

      # @return [Hash{Symbol => String}] the sections defined so far
      attr_reader :sections

      def initialize
        @sections = {}
      end

      # @param text [String] one-line statement of what the rule requires
      # @return [void]
      def description(text)
        @sections[:description] = text
      end

      # @param text [String] why the rule exists — the architectural reasoning
      # @return [void]
      def rationale(text)
        @sections[:rationale] = text
      end

      # @param text [String] how to bring violating code into compliance
      # @return [void]
      def fix_hint(text)
        @sections[:fix_hint] = text
      end

      # @param code [String] a short snippet that violates the rule
      # @return [void]
      def bad_example(code)
        @sections[:bad_example] = code
      end

      # @param code [String] a short snippet that satisfies the rule
      # @return [void]
      def good_example(code)
        @sections[:good_example] = code
      end

      # @param value [String] the stable identifier of the rule, e.g. +'no-if-in-controllers'+
      # @return [void]
      def id(value)
        @sections[:id] = value
      end

      # @param value [String, Symbol] the layer of the rule, e.g. +:controllers+
      # @return [void]
      def category(value)
        @sections[:category] = value
      end

      # @param value [Symbol] when agents must learn the rule: +:upfront+, +:progressive+ or +:deferred+
      # @return [void]
      def disclosure(value)
        @sections[:disclosure] = value
      end
    end
  end
end
