# Agent guide

How to work in this project.

## Commands

- Work with `just` recipes. Run `just` to list all commands.
- Run one time in each clone: `just setup`.
- Run `just check` before you finish, and fix each failure.

## Justfile rules

- Keep each recipe five lines or shorter.
- If a procedure needs more, put it in `script/<name>` and write one recipe line to run it. Look at `script/private` as an example.

## Private files

- Keep `.env`, `.env.*`, `*.private` and `*.private.*` out of Git. Files ending in `.example` are public.
- Never stage, copy or send a private file as plain text. Git hooks encrypt private files on commit. If only private files changed, run `just private-encrypt` first so Git has staged changes.
- Check `just private-status` before resolving conflicts. Use `--force <path>` only for the version the user chose. See [hook recovery](README.md#recover-from-a-hook-failure).

## Code style

- The code is the main documentation. If code needs an explanation, rename or simplify it first.
- Comments are rare. Write one only when it makes information easier to grep, the code cannot show it, and it fits in a few words. All three must be true.
- Read `docs/style.md` before your first edit. Its rules are mandatory and win over patterns in existing code.
- Before you finish, read your full diff. Delete each comment, docstring, log line and file that the task does not need.

## Changes

- Change the fewest files and lines that complete the task. Do not reformat files that the task does not touch.
- Keep the code simple. Do not add abstractions, options or layers that the task does not need.
- If you think a better approach exists, stop and ask the user before you continue.
- Search the code for an existing function, type or pattern before you write a new one. Extend or refactor what exists before you add something new.
- Follow the patterns that the code already uses, unless `docs/style.md` forbids them. To replace a pattern, change every use in the same change, or ask first.
- When you change an interface, update every caller in the same change. Do not keep old names, aliases or wrappers.
- Delete code that your change makes unused. Change the original file: do not make copies such as `_v2`, `_new`, `_old` or `.bak`. Delete scratch files before you finish.
- Finish what you start. Do not leave debug output or TODO comments: put open tasks in `.agent/CONTINUITY.md`. A stub or placeholder that must stay is a workaround.
- Never weaken, skip or delete a failing test to make it pass. Change a test only when the behavior it checks changed on purpose.
- Do not silence a linter or type error. Fix the cause, or add it as a workaround.
- Check the installed version in the lock file before you use a library API.
- Never put a secret in code. Read secrets from the environment or a private file.
- Use the standard library and existing dependencies first. Add a dependency only with a reason, and pin its version.
- Add tests for bug fixes and new features when the project has a test suite.

## Documentation

- README.md is the main introduction: what the project is, how to run it, how to build or deploy it. It grows with use, never with explanations.
- Every deeper topic gets its own `docs/<topic>.md` and one link line in the README. Create a docs file only when it earns its place. Never add summaries, reports or notes about your own work.
- `docs/architecture.md` describes the purpose, components, data flow, decisions and constraints of the project. Create it when the project has more than one component.
- Record each decision as one line under its Decisions heading: `YYYY-MM-DD: decision, reason`.
- Read the docs that describe the code before you change it.
- Update the docs in the same change as the code they describe.
- When you add a workaround, add its entry to `docs/workarounds.md` and its marker at each code site in the same change.
- When you remove a workaround, delete its entry and all its markers.
- When you update dependencies, check the "Remove when" condition of each entry in `docs/workarounds.md`.

## Project rules

Add a rule when the user states a rule for this project, or when a mistake shows that a rule is missing. Put code style rules in `docs/style.md` and all other rules here.

- Write one imperative line for each rule. Add the reason after a dash only when it is not clear.
- Do not repeat rules that are already in this file, in `docs/style.md` or in the global rules.
- Change or remove a rule when it is no longer true.
- Name each rule change in the closing summary.
- Put task state and discoveries in `.agent/CONTINUITY.md`, not here.
- Keep this file under 80 lines. Before you add a rule, merge or remove one that overlaps. Move detail that only some tasks need to the docs file of its topic, and leave a one-line pointer here.
