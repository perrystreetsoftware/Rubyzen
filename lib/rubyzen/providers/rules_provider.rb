module Rubyzen
  module Providers
    # Provides access to the lint rule definitions (+Rubyzen::Rule.new+ calls) within a declaration.
    module RulesProvider
      # @return [Rubyzen::Collections::RulesCollection] collection of rule declarations
      def rules
        Collections::RulesCollection.new(
          node.each_node(:send, :csend).filter_map do |send_node|
            next unless Declarations::RuleDeclaration.constructor?(send_node)

            Declarations::RuleDeclaration.new(send_node.block_node || send_node, self)
          end
        )
      end
    end
  end
end
