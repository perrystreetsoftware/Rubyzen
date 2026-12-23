---
name: setup-rubyzen-skill
description: Sets up the generated `rubyzen` skill in a Ruby project that uses the rubyzen-lint gem. Use when asked to set up the Rubyzen skill, generate a skill from the lint rules, or make AI agents read the lint rules before they write code.
---

# Set up the Rubyzen skill

Rubyzen generates a skill from the lint rules of a project. Agents read the skill before they write code. This skill tells you how to set that up.

Do the steps in this order. Do not commit unless the user asks you to.

## 1. Check the project

1. Find `rubyzen-lint` in `Gemfile.lock`. The version must be 0.6.0 or later. If it is older, ask the user before you update it.
2. Find the directory of the lint rules. It contains the files that call `zen_empty`, `zen_true` or `zen_false` (RSpec), or `assert_zen_empty`, `assert_zen_true` or `assert_zen_false` (Minitest). Common places are `spec/architecture`, `spec/rubyzen` and `test/architecture`.
3. Find out where the project keeps its skills: `.agents/skills`, `.claude/skills` or `.github/skills`. One of them can be a symbolic link to another. Use the real directory. If there is none, use `.agents/skills`. Claude Code reads only `.claude/skills`, so if the user uses Claude Code, make `.claude/skills` a symbolic link to `.agents/skills`.

## 2. Check the rules

The generator reads the `Rubyzen::Rule` that each lint rule passes as `rule:`. A lint rule without a `Rubyzen::Rule` is not in the skill.

1. Count the lint rules that have no `Rubyzen::Rule`.
2. If there are any, tell the user how many. Ask if you must add a `Rubyzen::Rule` to them now or later. The setup works with one rule or more.

Write each value as plain text: a string, a heredoc without `#{}`, or a symbol. The generator does not run the code, so it cannot read a variable or a method call.

## 3. Add the configuration

Create `.rubyzen.yml` in the root of the repository:

```yaml
skills:
  rules: spec/architecture     # the directory of the lint rules
  output: .agents/skills       # the directory from step 1
  name: rubyzen
  categories:
    controllers: Rules for controllers in app/controllers. Read them before you create or change a controller.
```

Add one entry to `categories` for each folder in the rules directory. Say what the folder is about, and when an agent must read its rules. Look at the rules in the folder first, so that the text is correct.

A rule file that is not in a folder has no category. Move it into a folder, or set `category` in its `Rubyzen::Rule`.

## 4. Generate the skill files

```bash
bundle exec rubyzen-skills
```

- If the command shows an error, correct the rule at that file and line. Then run the command again.
- If a helper file builds rules from variables, add the file to `exclude` in `.rubyzen.yml`, for example `exclude: spec/architecture/support/**/*.rb`.
- If two rules have the same id, set `id` in one of them. The default id is the file name: `no_ifs_spec.rb` becomes `no-ifs`.
- If the command shows a warning about a category, correct `categories` in `.rubyzen.yml`.

Open the new `SKILL.md` and two rule files. Make sure that a person can understand them.

## 5. Install the pre-commit hook

The hook generates the skill files when a commit changes a lint rule. After this step, nobody has to run the command.

1. Find the template: `$(bundle show rubyzen-lint)/hooks/pre-commit.example`.
2. Find out how the project manages its git hooks. Look at `git config core.hooksPath`, `.githooks`, `lefthook.yml`, `.overcommit.yml` and `.husky`.
3. If the project has a pre-commit hook, add the code of the template to it. Do not replace the hook. Note that the template ends early with `exit 0` when there is nothing to do.
4. If the project has no hook, copy the template to `.githooks/pre-commit`. Make it executable with `chmod +x`. Tell the user to run `git config core.hooksPath .githooks`. Each developer must do this one time.
5. Set the variables at the top of the template to the values in `.rubyzen.yml`.

## 6. Add the CI check

Add this step to the CI job that runs the lint rules:

```yaml
- name: Check that the Rubyzen skill files are up to date
  run: bundle exec rubyzen-skills --check
```

It finds commits from developers who did not install the hook.

## 7. Tell agents to read the skill

This step is important. Without it, an agent can start to write code before it reads the rules.

Add this text to the instructions file that the project uses. This is `AGENTS.md` or `CLAUDE.md`. If the project has both, and one does not include the other, add it to both:

```markdown
- Before you write or change Ruby code, read the `rubyzen` skill. It has the lint rules for each layer. CI fails on any violation.
- After you complete a task, run the lint rules and correct the violations.
```

## 8. Check the result

1. Run `bundle exec rubyzen-skills --check`. It must exit with 0.
2. Run the lint rules. They must give the same result as before.
3. Tell the user which files you changed, and what each developer must do (step 5).
