require_relative 'test_helper'
require 'tmpdir'

# The skill generator reads Rubyzen::Rule definitions from Minitest lint rules
# (for example a RULE constant in a Minitest::Test class) without RSpec.
class SkillsTest < Minitest::Test
  def test_generates_a_skill_from_minitest_rules
    Dir.mktmpdir do |root|
      rules = File.join(root, 'test/rubyzen/models')
      FileUtils.mkdir_p(rules)
      File.write(File.join(rules, 'no_callbacks_test.rb'), <<~RUBY)
        class NoCallbacksTest < Minitest::Test
          RULE = Rubyzen::Rule.new do
            description 'Models have no callbacks.'
            fix_hint 'Move the callback into an Action.'
          end

          def test_no_callbacks
            assert_zen_empty(models.macros.with_name('after_save'), rule: RULE)
          end
        end
      RUBY

      config = Rubyzen::Skills::Config.load(start_dir: root, overrides: { rules: ['test/rubyzen'] })
      result = Rubyzen::Skills::Generator.new(config).generate

      assert_equal ['no-callbacks'], result.catalog.entries.map(&:id)
      rule_file = File.read(File.join(root, '.agents/skills/rubyzen/references/models/no-callbacks.md'))
      assert_includes rule_file, "## How to fix\n\nMove the callback into an Action."
      refute defined?(RSpec), 'the generator must not load RSpec'
    end
  end
end
