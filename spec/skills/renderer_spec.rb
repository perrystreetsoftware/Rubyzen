require 'spec_helper'

RSpec.describe Rubyzen::Skills::Renderer, :skills do
  let(:categories) { { 'controllers' => 'Rules for controllers. Read them before you change a controller.' } }

  def renderer
    write_config('rules' => 'spec/rubyzen', 'categories' => categories)
    config = load_config
    described_class.new(Rubyzen::Skills::Catalog.load(config), config)
  end

  before do
    write_project_file('spec/rubyzen/controllers/no_ifs_lint_spec.rb', <<~'RUBY')
      RSpec.describe 'No ifs' do
        let(:rule) do
          Rubyzen::Rule.new do
            description "Controllers do not contain if\n statements [or unless]."
            rationale 'Controllers only orchestrate.'
            fix_hint 'Move the condition into a Service.'
            bad_example <<~CODE
              def index   
                return if banned?
              end
            CODE
            good_example "puts ```fenced```"
          end
        end
      end
    RUBY
  end

  it 'renders the skill file, one file for each layer and one file for each rule' do
    expect(renderer.files.keys).to eq(%w[SKILL.md references/controllers.md references/controllers/no-ifs.md])
  end

  it 'renders the front matter and the list of layers' do
    skill = renderer.files['SKILL.md']

    expect(skill).to start_with(<<~MARKDOWN)
      ---
      name: "rubyzen"
      description: "Architecture rules that Rubyzen lint rules enforce (tests that fail CI) for these layers: controllers. Use this skill before you create or change Ruby code in one of these layers. Open the file of the layer, then the rule files that you need."
      ---
      # Rubyzen architecture rules
    MARKDOWN
    expect(skill).to include(Rubyzen::Skills::Renderer::GENERATED_MARKER)
    expect(skill).to include('- [controllers](references/controllers.md) (1 rule): Rules for controllers. ' \
                             'Read them before you change a controller.')
    expect(skill).not_to include('## Always')
    expect(skill).not_to include('are not in this skill')
  end

  it 'renders the layer file with escaped link text on one line' do
    expect(renderer.files['references/controllers.md']).to eq(<<~MARKDOWN)
      # controllers rules

      Rules for controllers. Read them before you change a controller.

      - [Controllers do not contain if statements \\[or unless\\].](controllers/no-ifs.md)
    MARKDOWN
  end

  it 'renders the rule file with examples in fences that the code cannot close' do
    expect(renderer.files['references/controllers/no-ifs.md']).to eq(<<~MARKDOWN)
      # Controllers do not contain if statements [or unless].

      `no-ifs` · layer: controllers · disclosure: progressive

      ## Why

      Controllers only orchestrate.

      ## How to fix

      Move the condition into a Service.

      ## Bad

      ```ruby
      def index
        return if banned?
      end
      ```

      ## Good

      ````ruby
      puts ```fenced```
      ````

      Source: [no_ifs_lint_spec.rb](../../../../../spec/rubyzen/controllers/no_ifs_lint_spec.rb)
    MARKDOWN
  end

  it 'links the source relative to the rule file' do
    link = renderer.files['references/controllers/no-ifs.md'][/Source: \[.*\]\((.*)\)/, 1]
    rule_directory = File.join(project_root, '.agents/skills/rubyzen/references/controllers')

    expect(File.file?(File.expand_path(link, rule_directory))).to be(true)
  end

  it 'quotes the name, so that YAML does not read it as another type' do
    config = load_config(rules: ['spec/rubyzen'], name: 'no')
    skill = described_class.new(Rubyzen::Skills::Catalog.load(config), config).files['SKILL.md']

    expect(YAML.safe_load(skill.split('---')[1])['name']).to eq('no')
  end

  it 'escapes brackets and backslashes in link text, but not in code spans' do
    write_rule('spec/rubyzen/controllers/index_spec.rb', description: 'Use `params[:id]`, not [x] or a \\')

    expect(renderer.files['references/controllers.md'])
      .to include('- [Use `params[:id]`, not \\[x\\] or a \\\\](controllers/index.md)')
  end

  it 'puts a source link with spaces in angle brackets' do
    write_config('rules' => 'spec/my rules')
    write_rule('spec/my rules/models/no_callbacks_spec.rb', description: 'No callbacks.')
    config = load_config
    files = described_class.new(Rubyzen::Skills::Catalog.load(config), config).files

    expect(files['references/models/no-callbacks.md'])
      .to include('Source: [no_callbacks_spec.rb](<../../../../../spec/my rules/models/no_callbacks_spec.rb>)')
  end

  it 'shows the upfront rules in the body of SKILL.md, not in the description' do
    write_rule('spec/rubyzen/core/always_spec.rb', description: 'Freeze constants', fix_hint: 'Call `.freeze`.', disclosure: :upfront)
    write_rule('spec/rubyzen/core/later_spec.rb', description: 'Later.', disclosure: :deferred)
    write_rule('spec/rubyzen/everywhere_spec.rb', description: 'Everywhere.', disclosure: :upfront)

    files = renderer.files
    skill = files['SKILL.md']

    expect(skill.lines[2]).to start_with('description: ')
    expect(skill.lines[2]).not_to include('Freeze constants', 'Everywhere')
    expect(skill.lines[2]).to include('Use this skill before you create or change Ruby code. Open the file')
    expect(skill).to include("## Always\n\n### Freeze constants\n")
    expect(skill).to include("### Everywhere.\n\nFull rule: [everywhere](references/everywhere.md)")
    expect(skill).to include("### Freeze constants\n\n**How to fix:** Call `.freeze`.\n\nFull rule: [always](references/core/always.md)")
    expect(skill).to include('Rubyzen also enforces rules that are not in this skill.')
    expect(files.keys).to include('references/core/always.md', 'references/everywhere.md')
    expect(files.keys).not_to include('references/core.md', 'references/core/later.md')
  end

  it 'warns about a layer without a description and a description without a layer' do
    categories.replace('repos' => 'Rules for repositories.')

    rendered = renderer
    rendered.files

    expect(rendered.files['references/controllers.md']).to include('Rubyzen lint rules for the controllers layer.')
    expect(rendered.warnings).to eq([
      'the category `controllers` has no description. Add it to `skills.categories` in .rubyzen.yml.',
      'no progressive rule has the category `repos`. Remove it from `skills.categories`, or fix its spelling.'
    ])
  end

  it 'fails when the description is longer than the limit' do
    20.times { |i| write_rule("spec/rubyzen/#{'layer' * 10}#{i}/rule#{i}_spec.rb", description: 'A rule.') }

    expect { renderer.files }.to raise_error(Rubyzen::Skills::Error, /The limit is 1024.*fewer categories/)
  end

  it 'fails when an upfront rule and a layer file have one path' do
    write_rule('spec/rubyzen/everywhere_spec.rb', description: 'Everywhere.', id: 'controllers', disclosure: :upfront)

    expect { renderer.files }.to raise_error(Rubyzen::Skills::Error, %r{path references/controllers.md})
  end
end
