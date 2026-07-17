---
name: solution-ltcontrol
description: Develop, debug, review, test, and document the active SolutionLTControl system: LTControlServerPy Flask server plus solutionltcontrol Flutter mobile/desktop client. Ignore LTControlWPF.zip unless explicitly requested.
---

# SolutionLTControl Active Project Skill

## Scope

- Core: `LTControlServerPy/`
- Core: `solutionltcontrol/`
- Optional helper: `relay_simulator/`
- Ignore by default: `LTControlWPF.zip`, `SolutionLTControlHelp/`, `ComTest/`

## Required Reading

- `docs/04-AI辅助/项目上下文.md`
- `docs/00-项目总览/项目范围与代码边界.md`
- Relevant file under `docs/需求/`

## Workflow

1. Inspect code and existing tests before proposing changes.
2. Keep server and Flutter contracts synchronized.
3. Preserve protocol, storage consistency, authorization, and production topology.
4. Add nearby `修改时间` and `修改原因` comments to changed logical blocks where the format supports comments.
5. Run targeted tests and report exact results.
6. Never unpack or revive `LTControlWPF.zip` as part of normal work.
