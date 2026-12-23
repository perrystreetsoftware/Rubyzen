# Changelog

## [0.6.0]

### Added

- **`rubyzen-skills`**: a command that generates the files of an agent skill (agentskills.io format)
  from the `Rubyzen::Rule` definitions of the lint rules.
  - The skill has a `SKILL.md` file, one file for each layer, and one file for each rule.
  - The command reads the rule files without running them. It needs about 0.5 s for 80 rule files.
  - It reads RSpec and Minitest rule files in the same way.
  - Configure it in `.rubyzen.yml` with the `skills` keys `rules`, `exclude`, `output`, `name` and `categories`.
  - `--check` changes nothing. It exits with 1 when the skill files are out of date. Use it in CI.
  - `hooks/pre-commit.example` generates the skill files when a commit changes a rule.
  - Agents can use `skills/setup-rubyzen-skill` to set all this up in a project.
  - The Ruby API is `Rubyzen::Skills` (`Config`, `Catalog`, `Renderer`, `Writer`, `Generator`).
- **`Rubyzen::Rule#id`, `#category`, `#disclosure`**: optional sections that tell `rubyzen-skills`
  where to show a rule. `disclosure` is `:upfront`, `:progressive` (default) or `:deferred`.
  The sections do not change the failure message. Incorrect values raise `ArgumentError`.
- **`RuleDeclaration`**: a `Rubyzen::Rule.new` call in the source, read without running it.
  - It has `#id`, `#category`, `#disclosure`, the five text sections and `#to_rule`.
  - `#problems` tells why a definition is not literal.
  - `FileDeclaration#rules` and `FileCollection#rules` return a `RulesCollection`.

### Fixed

- `require 'rubyzen'` now works without Bundler, for example from an installed gem.
  Before, `Rubyzen::Project` and `Rubyzen::VERSION` were not defined in that case.

All additions are backward-compatible. A project that uses `rubyzen-skills` must give a literal value
(a string, a heredoc without interpolation, or a symbol) to every section of its rules.

## [0.5.1]

### Added

- **`ParameterDeclaration#keyword_rest?`** — true for a `**` / `**opts` method parameter.
- **`ParametersCollection#keyword_rest`** — keeps only keyword rest parameters
  (e.g. `services.all_methods.parameters.keyword_rest`).
- **`#statements`** on `BlockDeclaration` — the top-level statements of the block body as an
  `ExpressionsCollection` (each statement's `#source_code` is available). Bridged on
  `BlocksCollection`.

### Changed

- `ParameterDeclaration#name` returns `:**` for an anonymous `**` parameter (previously `nil`),
  so violation output is readable. Named parameters are unchanged.

## [0.5.0]

### Added

- **`RegexpDeclaration`** — a regular expression literal (`/.../` or `%r{...}`) with `#pattern`
  (the text between the delimiters, interpolated segments left out), `#options` (the flags,
  e.g. `[:i, :x]`) and `#name` (the full literal source).
- **`#regexps`** on `FileDeclaration` and `ClassDeclaration`, returning a `RegexpsCollection`.
  Bridged on `FileCollection` and `ClassesCollection`.

All additions are backward-compatible; no existing API changed.

## [0.4.0]

### Added

- **`Rubyzen::Rule`** — a structured explanation of a lint rule (`description`, plus optional
  `rationale`, `fix_hint`, `bad_example`, `good_example`), defined with a block DSL
  (`Rubyzen::Rule.new do description '...' end`) or keywords. Pass it as `rule:` to any RSpec
  matcher (`zen_empty(rule:)`, `zen_true(rule:) { }`, `zen_false(rule:) { }`) or Minitest assertion
  (`assert_zen_empty(collection, rule:)`, …). The failure message then shows `RULE:`, `WHY:`,
  `HOW TO FIX:`, `BAD:` and `GOOD:` sections ahead of the violations, giving developers and
  AI agents the context needed to fix a violation.
- **`ClassesCollection#constants`** — the constant references and assignments across every class,
  as a `ConstantsCollection` (e.g. `repos.constants.with_name('Singleton')`).

All additions are backward-compatible: plain string messages still work and take precedence over `rule:`.

## [0.3.0]

### Added

- **`ExpressionDeclaration`** — a value-expression primitive wrapping any AST node, with
  predicates (`constant?`, `local_variable?`, `method_call?`, `constructor?`, `hash_literal?`,
  `symbol?`, `string?`) and accessors (`constant_name`, `method_name`, `name`).
- **`#returns`** on `MethodDeclaration` and `BlockDeclaration` — the points at which it yields a
  value (the implicit final expression plus explicit `return`s) as `ReturnDeclaration`s
  (`#explicit?`, `#implicit?`, `#expression`), collected in a `ReturnsCollection` (`#expressions`).
  `#return_expressions` remains as a shortcut for `returns.expressions` — an `ExpressionsCollection`
  (`#hash_literals`, `#constants`). Both are bridged on `MethodsCollection` and `BlocksCollection`.
- **`CallSiteDeclaration#arguments`** — the call's arguments as an `ArgumentsCollection`
  (a subclass of `ExpressionsCollection`, so it keeps `#hash_literals`/`#constants`).
- **`CallSiteDeclaration#receiver_expression`** — the receiver modeled structurally (constant /
  constructor / local variable). `#receiver` (String const-name) is unchanged.
- **`CallSiteDeclaration#enclosing_blocks`** — the chain of enclosing `do..end`/`{ }` blocks
  (innermost first), as a `BlocksCollection`.
- **`#assignments`** on `MethodDeclaration` and `BlockDeclaration` — local-variable assignments
  (`AssignmentDeclaration`, with `#name` and `#value`) as an `AssignmentsCollection`. Bridged on
  `MethodsCollection` and `BlocksCollection`.

All additions are backward-compatible; no existing API changed.

## [0.2.0]

### Added

- **Minitest adapter.** Write architectural lint rules with Minitest using
  `require 'rubyzen/minitest'`. This provides the `assert_zen_empty`, `assert_zen_true`,
  and `assert_zen_false` assertions, which mirror the RSpec matchers.

### Changed

- **`rspec` is no longer a runtime dependency.** Rubyzen no longer depends 
  on RSpec at runtime; RSpec users should add `gem 'rspec'` (or `rspec-rails`)
  to their Gemfile. This allows Minitest users to not depend on RSpec.

### Migration from 0.1.x

- Change `require 'rubyzen'` to `require 'rubyzen/rspec'`.
- Ensure `gem 'rspec'` is in your Gemfile's test group.

## [0.1.0]

- Initial release
