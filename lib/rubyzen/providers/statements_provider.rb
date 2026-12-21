module Rubyzen
  module Providers
    # Provides the top-level statements of a block's body, as expressions.
    module StatementsProvider
      # A multi-statement body yields each statement; a single-expression body yields that
      # expression; an empty body yields nothing.
      #
      # @return [Rubyzen::Collections::ExpressionsCollection]
      def statements
        body = node.body
        statement_nodes = if body.nil?
                            []
                          elsif body.begin_type?
                            body.children
                          else
                            [body]
                          end

        Collections::ExpressionsCollection.new(
          statement_nodes.map do |statement_node|
            Declarations::ExpressionDeclaration.new(statement_node, self)
          end
        )
      end
    end
  end
end
