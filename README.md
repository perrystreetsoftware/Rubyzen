# Rubyzen

[![Gem Version](https://badge.fury.io/rb/rubyzen-lint.svg)](https://badge.fury.io/rb/rubyzen-lint)
[![CI](https://github.com/perrystreetsoftware/Rubyzen/actions/workflows/tests.yml/badge.svg)](https://github.com/perrystreetsoftware/Rubyzen/actions/workflows/tests.yml)
[![Docs](https://img.shields.io/badge/docs-yard-blue)](https://perrystreetsoftware.github.io/Rubyzen)

Rubyzen is an architectural linter for Ruby that allows you to write architectural lint rules as unit tests, inspired by [Konsist](https://github.com/LemonAppDev/konsist) (for Kotlin) and [Harmonize](https://github.com/perrystreetsoftware/Harmonize) (for Swift).

## Architectural linters in the era of AI-generated code

In the era of AI-generated code, architectural flaws and subtle bugs happen faster than ever. AI agents produce code that passes tests and looks reasonable but subtly violates your team's architecture. As more code is produced, faster, it becomes impractical for manual code reviews to catch all these violations.

Architectural lint rules act as deterministic guardrails. They catch the architectural or structural mistakes that AI introduces, such as calling the database from a presenter or performing business logic in a controller, before they get merged. And since they run as unit tests, they provide immediate feedback to the AI agents to fix their own code.

## Why Yet Another Linter?

Traditional linters such as [RuboCop](https://github.com/rubocop/rubocop) require dealing with the raw AST, which has a steep learning curve and makes rules hard to write, read, and maintain. Rubyzen abstracts away the AST details, providing a high-level API that allows developers to write lint rules in a more natural way — the same way we write tests.

## Advantages

- **Readable, Easy-to-Use API:** Rubyzen provides a high-level API to access files, classes, methods, parameters, and more, without having to deal with low-level AST operations.

- **Architectural Enforcement & Documentation:** By writing lint rules as tests, you can use the Given-When-Then style to enforce and document your architecture directly within the codebase.

- **Less Manual Reviews:** With architectural rules automatically enforced, code reviews can focus on complex issues instead of repeating the same architectural feedback.

- **AI-Friendly Feedback Loop:** When lint rules fail, the failure messages tell AI agents exactly what they violated and where, allowing them to self-correct their code.

## Setup

Add Rubyzen to your Gemfile's test group, alongside your test framework.

```ruby
group :test do
  gem 'rubyzen-lint'
  # gem 'rspec'      # if you use RSpec (or rspec-rails)
  # gem 'minitest'   # if you use Minitest
end
```

Then run `bundle install`.

Rubyzen auto-discovers your project structure (`app/`, `lib/`, `src/`, `spec/`) from your project root. If you need to lint other directories (e.g., `config/`, `db/`), see [Custom Paths](#custom-paths) below.

## Write your first set of lint rules

Create a spec file anywhere in your project (e.g., `spec/architecture/sample_spec.rb`) and start enforcing your architecture:

```ruby
require 'rubyzen/rspec'

RSpec.describe 'Architecture rules' do
  let(:project) { Rubyzen::Project.new }
  let(:controllers) { project.files.with_paths('app/controllers/').classes }
  let(:presenters) { project.files.with_paths('app/presenters/').classes }

  it 'controllers do not call ActiveRecord directly' do
    expect(controllers.all_methods.call_sites.with_name('where')).to zen_empty
  end

  it 'controllers inherit from ApplicationController' do
    expect(controllers).to zen_true { |c| c.superclass_name == 'ApplicationController' }
  end

  it 'presenters do not depend on repositories' do
    expect(presenters.all_methods.call_sites).to zen_false { |cs|
      cs.receiver&.end_with?('Repository')
    }
  end
end
```

You can find more sample lint rules in the [`sample_project/spec/`](sample_project/spec/) directory.

## Using Minitest

If you use Minitest instead of RSpec, replace `require 'rubyzen/rspec'` with `require 'rubyzen/minitest'` and use the equivalent Minitest assertions:

```ruby
require 'rubyzen/minitest'

class ArchitectureTest < Minitest::Test
  def controllers = Rubyzen::Project.new.files.with_paths('app/controllers/').classes

  def test_controllers_do_not_call_active_record_directly
    assert_zen_empty(controllers.all_methods.call_sites.with_name('where'))
  end
end
```

## Matchers and assertions

Rubyzen provides three checks for your architectural lint rules:

| Using RSpec | Using Minitest | Checks that |
|---|---|---|
| `zen_empty` | `assert_zen_empty(collection)` | the collection is empty |
| `zen_true { \|item\| }` | `assert_zen_true(collection) { \|item\| }` | the block returns true for every element |
| `zen_false { \|item\| }` | `assert_zen_false(collection) { \|item\| }` | the block returns false for every element |

All three accept an `allowlist:` of exceptions that are permanently exempt from the rule, a `baseline:` of known existing violations (technical debt) to fix over time, and a `rule:` that contains the description of the rule, why it is enforced, and how to fix the violations.

## Adding context to failure messages

Instead of a plain string in the failure message of a lint rule, you can pass a `Rubyzen::Rule`. The failure then tells the reader what the rule requires, why it exists, and how to fix the violation. This helps AI agents understand and fix the violations more reliably:

```ruby
let(:rule) do
  Rubyzen::Rule.new do
    description 'Controllers do not contain if statements.'
    rationale <<~TEXT
      Controllers only orchestrate; business logic belongs in a Service.
    TEXT
    fix_hint 'Move the condition into a Service and call it from the controller.'
    bad_example <<~RUBY
      return error(:forbidden) if profile.banned?
    RUBY
    good_example <<~RUBY
      Services::Profiles::Update.new.call(profile:)
    RUBY
  end
end

it 'controllers have no if statements' do
  expect(controllers.all_methods.if_statements).to zen_empty(rule:, baseline: ['LegacyController'])
end
```

## Generate a skill from your lint rules

Rubyzen can generate a skill from your lint rules, so that AI agents know the rules before they write code.

We recommend this for every project that uses AI agents. Without the skill, an agent learns about a rule only when the rule fails, and by then the code is already there. With the skill, the agent reads the rules first and writes code that follows them. At the end of the task, fewer lint rules fail and the agent has less code to correct.

### Setup

Give this prompt to your agent:

```
Set up the Rubyzen skill in this project. Follow the instructions in
https://raw.githubusercontent.com/perrystreetsoftware/Rubyzen/main/skills/setup-rubyzen-skill/SKILL.md
```

The agent adds the configuration, generates the skill files, installs a pre-commit hook and adds a CI check. It also adds an instruction to your `AGENTS.md` or `CLAUDE.md` file, so that agents read the skill before each task. To do the setup yourself, follow the steps in the [same file](skills/setup-rubyzen-skill/SKILL.md).

After the setup, the hook generates the skill files each time you commit a change to a lint rule. Do not edit these files. The setup works with RSpec and Minitest.

### Categories

The skill puts the lint rules into categories, so that an agent reads only the rules that it needs. The category of a rule is the folder of its file. For example, `spec/architecture/controllers/no_ifs_spec.rb` is in `controllers`. To use a different category, set `category` in the `Rubyzen::Rule`.

Describe each category in `.rubyzen.yml`. Say what it is about, and when an agent must read its rules:

```yaml
skills:
  rules: spec/architecture
  categories:
    controllers: Rules for controllers in app/controllers. Read them before you create or change a controller.
    models: Rules for ActiveRecord models. Read them before you create or change a model.
```

### Disclosure

Set `disclosure` in a `Rubyzen::Rule` to choose when agents read the rule. This is the same idea as progressive disclosure in agent skills: an agent reads only what it needs for the task.

- `:progressive` (default): agents read the rule only when they work on related code. For example, they read a rule about controllers when the task changes a controller. Use it for most rules.
- `:upfront`: agents read the rule for every task that changes Ruby code. Use it only for the few rules that apply everywhere, because agents read them each time.
- `:deferred`: agents do not read the rule before a task. They see it only if their code breaks the rule and the test fails. Use it for rules that agents rarely break.

```ruby
Rubyzen::Rule.new do
  disclosure :upfront
  description 'Code does not rescue StandardError.'
  fix_hint 'Rescue the specific error that you expect.'
end
```

The category and the disclosure change only the skill. The lint rule works the same.

## Run your lint rules

```bash
# If you use RSpec:
bundle exec rspec spec/architecture/

# If you use Minitest in Rails:
bin/rails test test/architecture
```

If you use Minitest outside of Rails, you can use a `Rake::TestTask` to run all lint rules in `test/architecture/`.

## Custom Paths

By default, `Rubyzen::Project.new` scans `app/`, `lib/`, `src/`, and `spec/`. If you need to lint other directories (e.g., `config/`, `db/`), add them explicitly, otherwise those files won't be scanned and queries against them will return empty results.

```ruby
# In your spec file — scope to specific directories
project = Rubyzen::Project.new(['app/models', 'app/controllers'])

# Or in spec/spec_helper.rb — configure globally for all specs
Rubyzen.configure do |config|
  config.paths = ['app', 'lib', 'config']
end
```

## CI Integration

Add a step to your existing CI workflow to run your lint rules automatically when a PR is opened:

```yaml
- name: Run architecture lint rules
  run: bundle exec rspec spec/architecture/
```

If you use Minitest in Rails, run `bin/rails test test/architecture` instead. For plain Ruby apps, use the `Rake::TestTask` described above.

## AI Agent Skills

To set up the skill that Rubyzen generates from your lint rules, use [`setup-rubyzen-skill`](skills/setup-rubyzen-skill/SKILL.md). See [Generate a skill from your lint rules](#generate-a-skill-from-your-lint-rules).

Rubyzen also includes agent skills in `.claude/skills/` (also symlinked at `.github/skills/`) that work with both Claude Code and GitHub Copilot:

| Skill | Purpose |
|---|---|
| `write-lint-rule` | Write an architectural lint rule using the Rubyzen API |
| `run-lint-rules` | Run sample project lint rules and verify the violations are detected |
| `expand-rubyzen` | Add a new Rubyzen API (Declaration + Provider + Collection) |
| `add-rubyzen-tests` | Write unit tests for Rubyzen's own components |
| `run-tests` | Run Rubyzen's unit test suite |

## Contributing

Contributions are welcome! See [CONTRIBUTING.md](CONTRIBUTING.md) for instructions on setting up the project, enhancing the API, and adding tests.

## Perry Street Software is hiring

If you are a Ruby or DevOps engineer excited about [application architecture](https://itnext.io/a-visual-history-of-web-api-architecture-c36044df2ac7) on a platform running at very large scale, check out our [careers](https://www.perrystreet.com/careers) page! Our company has written extensively about our technical approach on the [Perry Street Software Engineering Blog](https://medium.com/perry-street-software-engineering).
