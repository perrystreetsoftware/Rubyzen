module Rubyzen
  module Collections
    # Collection of method parameter declarations.
    #
    # @example Filtering parameters by name
    #   controllers.all_methods.parameters.with_name('id')
    class ParametersCollection < BaseCollection
      include Rubyzen::Providers::CollectionFilterProvider

      # Keeps only keyword rest parameters (`**` or `**opts`).
      #
      # @example
      #   services.all_methods.parameters.keyword_rest
      #
      # @return [ParametersCollection]
      def keyword_rest
        filter(&:keyword_rest?)
      end
    end
  end
end
