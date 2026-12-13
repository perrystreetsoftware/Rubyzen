module Rubyzen
  module Providers
    # Provides access to regular expression literals within a declaration.
    module RegexpsProvider
      # @return [Rubyzen::Collections::RegexpsCollection] collection of regexp declarations
      def regexps
        Collections::RegexpsCollection.new(
          node.each_descendant(:regexp).map do |regexp_node|
            Declarations::RegexpDeclaration.new(regexp_node, self)
          end
        )
      end
    end
  end
end
