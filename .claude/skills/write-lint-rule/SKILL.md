---
name: write-lint-rule
description: Write an architectural lint rule for a Ruby project using the Rubyzen API. Use this skill when the user wants to create a new lint rule, enforce an architectural constraint, add a code quality check, or write an RSpec or Minitest test that validates code structure. Also trigger when the user says things like "controllers shouldn't do X", "models must always Y", "enforce that Z", or "add a rule for".
---

# Writing a Lint Rule with Rubyzen

You are writing an architectural lint rule as an RSpec test using Rubyzen's high-level API. Lint rules enforce structural constraints on a Ruby codebase without touching raw AST.

## Step 0: Understand the Available API

Read `CLAUDE.md` to understand the full API surface. Pay special attention to:
- The **Data Flow** tree (what collections are available and how they chain)
- The **Declaration Reference** table (what methods each declaration exposes)
- The **Matchers** section (what assertions are available)

Also read `sample_project/spec/spec_helper.rb` to see how collections are set up.

## Step 1: Translate the Rule to API Calls

Every lint rule follows this mental model:

```
SCOPE → FILTER → EXTRACT → ASSERT
```

1. **SCOPE**: Start from `project.files` and narrow to the right files
2. **FILTER**: Chain collection methods to isolate the code you care about
3. **EXTRACT**: Get the specific declarations to check
4. **ASSERT**: Use a matcher to enforce the constraint

**Examples of translating English rules to API calls:**

| English Rule | Rubyzen API |
|---|---|
| "Controllers must not call `.where`" | `controllers.all_methods.call_sites.with_name('where')` → `zen_empty` |
| "Models must not define methods ending with `?`" | `models.all_methods.with_name_ending_with('?')` → `zen_empty` |
| "All service classes must inherit from BaseService" | `services` → `zen_true { \|k\| k.superclass_name == 'BaseService' }` |
| "Presenters must not use repository classes" | `presenters.all_methods.call_sites.with_receiver('UserRepo')` → `zen_empty` |
| "No class should have more than 200 lines" | `all_classes` → `zen_true { \|k\| k.lines_of_code <= 200 }` |
| "Every public method must have at most 3 parameters" | `methods.filter(&:public?)` → `zen_true { \|m\| m.parameters.size <= 3 }` |

## Step 2: Set Up the Shared Context

Lint rules use a shared context in `spec_helper.rb` that provides pre-built collections. Read the existing `spec_helper.rb` in the target project's spec directory. If it doesn't exist, create one:

```ruby
require 'rubyzen/rspec'

RSpec.configure do |config|
  RSpec.shared_context 'project_config' do
    let(:project) { Rubyzen::Project.new }
    let(:files) { project.files.with_paths('src/') }

    # Scope collections by directory
    let(:controllers) { project.files.with_paths('src/controllers/').classes }
    let(:models) { project.files.with_paths('src/models/').classes }
    let(:services) { project.files.with_paths('src/services/').classes }
    let(:repos) { project.files.with_paths('src/repos/').without_paths('/spec/').classes }
    let(:test_files) { project.files.with_paths('spec/') }
    # Add more as needed...
  end

  # Auto-include in all specs so you don't need include_context in every file
  config.include_context 'project_config'
end
```

## Step 3: Write the Lint Rule

Create a spec file in the appropriate directory. If the shared context is auto-included via `config.include_context`, you don't need to include it manually:

```ruby
require_relative '../spec_helper'

RSpec.describe 'Rule: Controllers must not call ActiveRecord directly' do
  # `controllers`, `models`, etc. are available from the shared context

  it 'controllers do not use .where' do
    violations = controllers
      .all_methods
      .call_sites
      .with_name('where')

    expect(violations).to zen_empty
  end

  it 'controllers do not use .find_by' do
    violations = controllers
      .all_methods
      .call_sites
      .with_name('find_by')

    expect(violations).to zen_empty
  end
end
```

## Available Matchers

### `zen_empty`
Asserts the collection has no elements. Use for "must not" / "should never" rules. Supports `allowlist:` and `baseline:` for gradual adoption.

```ruby
expect(violations).to zen_empty
expect(violations).to zen_empty(rule:)  # a Rubyzen::Rule — see "Explaining the Rule" below

# Allowlist: permanently accepted exceptions
expect(violations).to zen_empty(allowlist: ['LegacyController'])

# Baseline: existing violations to fix over time (stale entries cause failure)
expect(violations).to zen_empty(baseline: ['OldController', 'AncientController'])
```

Entries match against `name`, `class_name`, `file_path`, or `file_path:line`. Stale entries (listed but no longer violating) cause test failure — this prevents the baseline from going stale.

### `zen_true { |item| ... }`
Asserts the block returns `true` for ALL elements. Use for "must always" / "every X should" rules. Supports `allowlist:` and `baseline:` for items that fail the check.

```ruby
expect(services).to zen_true { |klass| klass.superclass_name == 'BaseService' }

# With baseline for gradual adoption
expect(services).to zen_true(baseline: ['LegacyService']) { |klass| klass.superclass_name == 'BaseService' }
```

**IMPORTANT:** Use `{ }` braces, NOT `do...end`. Due to Ruby operator precedence, `do...end` binds to `expect()` instead of the matcher, causing a silent bug.

### `zen_false { |item| ... }`
Asserts the block returns `false` for ALL elements. Inverse of `zen_true`. Supports `allowlist:` and `baseline:` for items that fail the check.

```ruby
expect(models).to zen_false { |m| m.name.end_with?('Helper') }

# With baseline for gradual adoption
expect(models).to zen_false(baseline: ['OldHelper']) { |m| m.name.end_with?('Helper') }
```

## Minitest variant

Rubyzen includes a Minitest adapter alongside the RSpec matchers. The `SCOPE → FILTER → EXTRACT → ASSERT` model is identical — only the assertion call changes. The assertions mirror the matchers one-to-one, including the same `allowlist:` / `baseline:` support and the same rich failure messages.

**Shared context** — define a `test/test_helper.rb` that requires the Minitest adapter and provides a base class with pre-built collections (the Minitest counterpart of the RSpec shared context):

```ruby
# test/test_helper.rb
require 'rubyzen/minitest'
require 'minitest/autorun'

class LintTestCase < Minitest::Test
  def project = @project ||= Rubyzen::Project.new

  # Scope collections by directory
  def controllers = @controllers ||= project.files.with_paths('src/controllers/').classes
  def models      = @models      ||= project.files.with_paths('src/models/').classes
  def services    = @services    ||= project.files.with_paths('src/services/').classes
  # Add more as needed...
end
```

**Assertion equivalents:**

| RSpec matcher | Minitest assertion |
|---|---|
| `expect(c).to zen_empty` | `assert_zen_empty(c)` |
| `expect(c).to zen_empty(rule:)` | `assert_zen_empty(c, rule: RULE)` |
| `expect(c).to zen_empty("msg")` | `assert_zen_empty(c, message: "msg")` |
| `expect(c).to zen_empty(allowlist: [...], baseline: [...])` | `assert_zen_empty(c, allowlist: [...], baseline: [...])` |
| `expect(c).to zen_true { \|x\| ... }` | `assert_zen_true(c) { \|x\| ... }` |
| `expect(c).to zen_false { \|x\| ... }` | `assert_zen_false(c) { \|x\| ... }` |

Note the custom message is a positional arg in RSpec but the `message:` keyword in Minitest.

**Example:**

```ruby
require 'test_helper'

# `controllers`, `models`, etc. are available from the LintTestCase base class
class ControllersTest < LintTestCase
  def test_controllers_do_not_use_where
    assert_zen_empty(controllers.all_methods.call_sites.with_name('where'))
  end

  def test_controllers_inherit_from_application_controller
    assert_zen_true(controllers) { |c| c.superclass_name == 'ApplicationController' }
  end
end
```

The `{ }`-vs-`do...end` precedence caveat does **not** apply here (the block binds to the assertion method call either way), but `{ }` is still recommended for consistency.

## Common API Patterns

### Filtering by file path
```ruby
files.with_paths('app/controllers/')      # files whose path includes this string
files.without_paths('/spec/', '/test/')    # exclude test files
```

### Filtering by name
```ruby
classes.with_name('UsersController')
classes.with_name_ending_with('Controller')
classes.with_name_starting_with('Admin')
classes.with_name_including('Service')
classes.without_name('BaseController')
```

### Traversing the hierarchy
```ruby
classes.all_methods                        # MethodsCollection (instance + class methods)
classes.all_methods.call_sites             # CallSiteCollection across all methods
classes.all_methods.parameters             # ParametersCollection
classes.attributes                         # AttributesCollection
classes.macros                             # MacrosCollection
classes.macros.with_name('belongs_to')     # filter macros by name
```

### Call site analysis
```ruby
call_sites.with_receiver('User')           # calls on specific receiver
call_sites.with_name('where')              # calls to specific method
call_sites.with_symbol(:admin)             # calls with specific symbol arg
call_sites.with_keyword_arg(:foreign_key)  # calls with specific keyword arg
```

### Method properties
```ruby
methods.filter(&:private?)                 # private methods
methods.filter(&:public?)                  # public methods
method.lines_of_code                       # number of lines
method.parameters                          # ParametersCollection
method.call_sites                          # CallSiteCollection
method.if_statements                       # DeclarationCollection
method.rescues                             # RescuesCollection
method.raises                              # RaisesCollection
```

### Class properties
```ruby
klass.superclass_name                      # parent class name
klass.superclass_prefix?('Base')           # inheritance check
klass.top_level_module                     # e.g., "Admin" for Admin::UsersController
klass.instance_methods                     # only instance methods
klass.class_methods                        # only class methods
```

### Combining collections
```ruby
# Use + to merge collections of the same type
(jobs + services).all_methods.call_sites   # call sites across both
(controllers + presenters).all_methods     # methods from both layers
```

### Custom filtering with `filter`
For complex rules that can't be expressed with built-in filters, use `filter` with a block:

```ruby
# Find calls to deliver that have request_guid but not remote_addr
deliver_calls = call_sites
  .with_receiver('Relay')
  .with_method_name('deliver')

violations = deliver_calls.filter do |site|
  site.keyword_args.include?(:request_guid) &&
    !site.keyword_args.include?(:remote_addr)
end

expect(violations).to zen_empty
```

### Block analysis
```ruby
file.blocks                                # top-level blocks
file.blocks.with_method_name('describe')   # RSpec describe blocks
block.call_sites                           # calls within the block
```

## Explaining the Rule

Every lint rule should explain itself with a `Rubyzen::Rule`, passed as `rule:` to any matcher or assertion. When the rule fails, the reader (often an AI agent fixing the code) sees what the rule requires, why it exists, and how to fix it — not just a list of violations. Without that context the "fix" is often to work around the rule instead of fixing the actual production violation.

```ruby
RSpec.describe 'No if statements in controllers' do
  it 'has no if statements in methods' do
    expect(controllers.all_methods.if_statements).to zen_empty(rule:, baseline:)
  end

  let(:rule) do
    Rubyzen::Rule.new do
      description 'Controllers do not contain if statements.'
      rationale <<~TEXT
        Controllers only orchestrate a request. Branching in them hides business logic
        where it cannot be reused or unit-tested.
      TEXT
      fix_hint 'Move the condition into a Service and call it from the controller.'
      bad_example <<~RUBY
        def call
          return error(:forbidden) if profile.banned?
        end
      RUBY
      good_example <<~RUBY
        def call
          Services::Profiles::Update.new.call(profile:)
        end
      RUBY
    end
  end

  let(:baseline) { %w[LegacyController] }
end
```

| Section | Write it as |
|---|---|
| `description` | One sentence stating what the code must (not) do. |
| `rationale` | The architectural reason — *why*, not a restatement of the description. |
| `fix_hint` | The concrete change that brings a violation into compliance. |
| `bad_example` / `good_example` | Short snippets; heredocs keep their indentation. |

- Use the block DSL. Write prose as a plain string, or as a `<<~TEXT` heredoc when it spans lines. Write examples as `<<~RUBY` heredocs, or another delimiter such as `<<~TREE` when an example isn't Ruby. Examples are strings on purpose: Rubyzen parses spec files too, so example code written as real Ruby would show up as real call sites in rules that scan specs.
- For a one-line rule, keywords are fine: `Rubyzen::Rule.new(description: '...', fix_hint: '...')`. Don't mix keywords with a block.
- Inside the block, `self` is the builder. You can also take the builder as a parameter: `Rubyzen::Rule.new { |r| r.description '...' }`.
- Give every section a literal value: a string, a heredoc without `#{}` interpolation, or a symbol. `rubyzen-skills` reads the rules without running them (see [Fields for the generated skill](#fields-for-the-generated-skill)). It stops with an error when a section is a variable, a method call or an interpolated string.
- In RSpec, define the rule as `let(:rule)` (a constant inside a `describe` block leaks into the global namespace). In Minitest, define it as a constant on the test class: `RULE = Rubyzen::Rule.new do ... end`.
- When one file has several `it` blocks that check different things, give each its own rule (`let(:ifs_rule)`, `let(:size_rule)`).
- A plain string message still works and takes precedence if both are passed, but prefer `rule:`.

### Fields for the generated skill

Rubyzen generates a skill from the lint rules, so that agents can read the rules before they write code (see the README). A `Rubyzen::Rule` has three fields for this skill. Most rules do not need them. They change only the skill. The lint rule works the same.

| Field | What it is | Default | Set it when |
|---|---|---|---|
| `category` | The category of the rule in the skill | The folder of the file: `spec/rubyzen/controllers/…` → `controllers` | The file is not in the correct folder for its layer |
| `id` | The file name of the rule in the skill | The name of the file: `no_ifs_lint_spec.rb` → `no-ifs` | Two rules get the same id, for example because one file has two rules |
| `disclosure` | Who sees the rule, and when | `:progressive`: agents see the rule when they open its category | `:upfront`: the rule applies to almost all code, so agents must see it each time they open the skill. `:deferred`: agents need the rule only when it fails, so it is not in the skill |

```ruby
Rubyzen::Rule.new do
  id 'no-ifs-in-controllers'
  category :controllers
  disclosure :upfront
  description 'Controllers do not contain if statements.'
  # ...
end
```

If the project has the pre-commit hook of Rubyzen, the hook generates the skill files. If not, run `bundle exec rubyzen-skills` and commit the result. Do not edit the skill files.

## Failure Messages

With a rule, the failure message is the rule followed by the violations. Every violation lists its element name, class, and `file:line`, so it is immediately actionable:

```
RULE: Controllers do not contain if statements.

WHY: Controllers only orchestrate a request. ...

HOW TO FIX: Move the condition into a Service and call it from the controller.

BAD:
def call
  return error(:forbidden) if profile.banned?
end

GOOD:
...

Violations:
  - element: call
  - class: Controllers::Profiles::Update
  - file: app/controllers/profiles/update.rb:5
Stale baseline entries:
  - LegacyController
```

`Stale baseline entries` / `Stale allowlist entries` are entries that no longer match any violation. Remove them from the list.

## Checklist

- [ ] Rule file is in the correct spec directory
- [ ] Shared context is available (auto-included or via `include_context 'project_config'`)
- [ ] Uses `zen_empty` for "must not" rules, `zen_true { }` for "must always" rules
- [ ] Uses `{ }` braces (not `do...end`) with `zen_true`/`zen_false`
- [ ] Passes a `Rubyzen::Rule` via `rule:` with a description, rationale, fix hint, and bad/good examples
- [ ] Every section of the `Rubyzen::Rule` is a literal (no variables, method calls or `#{}` interpolation)
- [ ] When the project uses `rubyzen-skills`: `bundle exec rubyzen-skills` runs without errors
- [ ] `bundle exec rspec path/to/spec` runs successfully
