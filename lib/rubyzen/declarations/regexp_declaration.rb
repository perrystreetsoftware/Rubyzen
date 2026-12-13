module Rubyzen
  module Declarations
    # Represents a regular expression literal (+/.../+ or +%r{...}+).
    #
    # @example
    #   regexp = file.regexps.first
    #   regexp.pattern  #=> "\\A\\d+\\z"
    #   regexp.options  #=> [:i]
    #
    class RegexpDeclaration
      include Rubyzen::Providers::FilePathProvider
      include Rubyzen::Providers::LineNumberProvider
      include Rubyzen::Providers::ClassNameProvider
      include Rubyzen::Providers::SourceCodeProvider

      # @return [RuboCop::AST::RegexpNode]
      attr_reader :node

      # @return [FileDeclaration, ClassDeclaration]
      attr_reader :parent

      # @param node [RuboCop::AST::RegexpNode] the AST node
      # @param parent [FileDeclaration, ClassDeclaration] the parent declaration
      def initialize(node, parent)
        @node = node
        @parent = parent
      end

      # Returns the full source of the literal, including delimiters and options.
      #
      # @return [String] e.g. +"/\\d+/i"+
      def name
        source_code
      end

      # Returns the literal text between the delimiters, with interpolated +#{}+ segments left out.
      #
      # @return [String] e.g. +"^abc$"+ for +/^abc$/i+
      def pattern
        node.content
      end

      # Returns the option flags of the literal.
      #
      # @return [Array<Symbol>] e.g. +[:i, :x]+
      def options
        node.regopt.children
      end
    end
  end
end
