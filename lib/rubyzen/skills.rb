module Rubyzen
  # Generates an agent skill from the lint rules of a project.
  #
  # The generator reads the +Rubyzen::Rule.new+ definitions in the rule files without running
  # them (see {Declarations::RuleDeclaration}), so it is fast enough for a pre-commit hook. It
  # supports RSpec and Minitest rule files in the same way. It generates the files of one skill in
  # the agentskills.io format:
  #
  #   <output>/<name>/
  #     SKILL.md                        the upfront rules and the list of layers
  #     references/<category>.md        the progressive rules of one layer, with links
  #     references/<category>/<id>.md   one rule: why, how to fix, bad and good example
  #
  # Configure it in +.rubyzen.yml+ and run it with the +rubyzen-skills+ command:
  #
  #   skills:
  #     rules: spec/rubyzen        # the directory of the lint rules (required)
  #     output: .agents/skills     # the directory that holds the skill folder (default)
  #     name: rubyzen              # the skill folder and the skill name (default)
  #     categories:                # what each layer is, and when to read its rules
  #       controllers: Rules for Sinatra controllers. Read before you create or change a controller.
  #
  # @example Generating the skill from Ruby
  #   config = Rubyzen::Skills::Config.load
  #   result = Rubyzen::Skills::Generator.new(config).generate
  #   result.summary.written #=> ["SKILL.md", "references/controllers.md", ...]
  module Skills
    # A problem that stops the generation. The message tells the user what to do.
    class Error < Rubyzen::Error; end
  end
end
