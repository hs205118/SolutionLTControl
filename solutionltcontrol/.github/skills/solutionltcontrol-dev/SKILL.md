---
name: solutionltcontrol-dev
description: 'Use when working on the SolutionLTControl Flutter project, including feature development, bug fixing, refactoring, architecture analysis, asset/config changes, and repository-specific conventions.'
argument-hint: 'Task to perform in the SolutionLTControl project'
---

# SolutionLTControl Development

## When To Use
- Editing Flutter or Dart code in this repository
- Updating assets, configuration, or localization files
- Fixing bugs or tracing repository-specific behavior
- Applying SolutionLTControl-specific delivery conventions

## Project Facts
- This is a Flutter application with main implementation code under `lib/`.
- UI work is typically under `lib/presentation/` and service/data logic is under `lib/services/` and `lib/data/`.
- Static analysis may be blocked by lockfile issues, so `flutter analyze --no-pub` is the safer default validation command.

## Required Change Annotation
- Any change in a file that supports comments must include a nearby modification comment for the edited logical block.
- Each modification comment must contain:
  - `修改时间` using `YYYY-MM-DD`
  - `修改原因` with a concise explanation
- Recommended format for Dart and similar languages:
  `// 修改时间：2026-03-10  修改原因：说明本次修改目的`
- If the target format does not support comments, keep the file valid and document the exception in the response.

## Working Procedure
1. Inspect the relevant module before editing and keep changes scoped to the user request.
2. When editing code, add or update the modification comment next to the changed block.
3. Preserve existing architecture and naming patterns unless the task explicitly requires broader changes.
4. Run targeted validation when practical, with `flutter analyze --no-pub` as the default repo-safe analysis command.
5. Report any comment-format exceptions for non-commentable files in the final response.