module Rubyzen
  module Collections
    # Collection of {Rubyzen::Declarations::RegexpDeclaration} found in files or classes.
    #
    # @example Filtering regexps by pattern
    #   project.files.regexps.filter { |regexp| regexp.pattern.include?('^') }
    class RegexpsCollection < BaseCollection
      include Rubyzen::Providers::CollectionFilterProvider
    end
  end
end
