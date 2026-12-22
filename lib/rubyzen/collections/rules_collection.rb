module Rubyzen
  module Collections
    # Collection of {Rubyzen::Declarations::RuleDeclaration}: the +Rubyzen::Rule.new+ definitions
    # in a file. The name of a rule is its id.
    #
    # @example The definitions that +rubyzen-skills+ cannot read
    #   file.rules.filter { |rule| rule.problems.any? }
    class RulesCollection < BaseCollection
      include Rubyzen::Providers::CollectionFilterProvider
    end
  end
end
