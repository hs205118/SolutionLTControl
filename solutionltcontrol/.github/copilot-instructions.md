# SolutionLTControl Guidelines

## Project Context
- This repository is a Flutter application and most changes will be in `lib/`, `assets/`, and platform folders.
- Prefer minimal, focused changes that match the existing code style and architecture.

## Build And Validation
- Prefer targeted validation first.
- If a static analysis pass is needed, prefer `flutter analyze --no-pub` because this repository may be blocked by `pubspec.lock` issues during a normal analyze run.

## Change Annotation Requirement
- For every future code or config change in files that support comments, add a nearby modification comment for the changed logical block.
- Each modification comment must include both `修改时间` and `修改原因`.
- Use the current task date for `修改时间` in `YYYY-MM-DD` format unless the user asks for a different format.
- Keep the comment concise and directly related to the edited block.
- If the file format does not support comments, do not add invalid comments; mention the exception in the response instead.

## Comment Examples
- Dart, Java, Kotlin, C, C++, JavaScript, TypeScript:
  `// 修改时间：2026-03-10  修改原因：修复设备切换后的状态同步`
- YAML, Python, Shell:
  `# 修改时间：2026-03-10  修改原因：补充初始化配置校验`
- CSS:
  `/* 修改时间：2026-03-10  修改原因：调整页面头部样式 */`