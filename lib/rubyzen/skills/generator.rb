module Rubyzen
  module Skills
    # Generates the skill of a configuration: reads the {Catalog}, renders it with the
    # {Renderer} and writes it with the {Writer}.
    #
    # @example Generating the skill files
    #   result = Rubyzen::Skills::Generator.new(Rubyzen::Skills::Config.load).generate
    #   result.summary.removed #=> ["references/repos/no-singleton-in-repos.md"]
    #
    # @example Checking that the committed skill files are up to date (for CI)
    #   result = Rubyzen::Skills::Generator.new(Rubyzen::Skills::Config.load).check
    #   result.changes #=> ["update SKILL.md"]
    class Generator
      # The outcome of a run.
      #
      # * +catalog+ — the rules that the generator read
      # * +files+ — the content of each file of the skill, by relative path
      # * +warnings+ — problems that did not stop the generation
      # * +summary+ — what {#generate} changed ({Writer::Summary}); nil for {#check}
      # * +changes+ — the differences that {#check} found; nil for {#generate}
      Result = Struct.new(:catalog, :files, :warnings, :summary, :changes, keyword_init: true)

      # @return [Config]
      attr_reader :config

      # @param config [Config]
      def initialize(config)
        @config = config
      end

      # Generates the skill files.
      #
      # @return [Result]
      # @raise [Rubyzen::Skills::Error]
      def generate
        catalog, renderer = render
        summary = Writer.new(config.skill_path).write(renderer.files)
        Result.new(catalog:, files: renderer.files, warnings: catalog.warnings + renderer.warnings, summary:)
      end

      # Compares the skill on disk with the rules and changes nothing.
      #
      # @return [Result] +changes+ is empty when the skill files are up to date
      # @raise [Rubyzen::Skills::Error]
      def check
        catalog, renderer = render
        changes = Writer.new(config.skill_path).changes(renderer.files)
        Result.new(catalog:, files: renderer.files, warnings: catalog.warnings + renderer.warnings, changes:)
      end

      private

      def render
        catalog = Catalog.load(config)
        if catalog.entries.empty?
          raise Error, "found no Rubyzen::Rule in #{config.rules_paths.join(', ')}. " \
                       'Pass a Rubyzen::Rule as `rule:` to your lint rules first.'
        end

        renderer = Renderer.new(catalog, config)
        renderer.files
        [catalog, renderer]
      end
    end
  end
end
