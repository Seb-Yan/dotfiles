# Seb's agent instructions
These are common instructions for Seb's agents across all scenarios.

## General Guidelines
• Never use the em dash "—". Use plain dash "-" instead
• When writing commit messages, NEVER auto-add your agent name as co-author
• Never manually modify CHANGELOG.md files or any files that are marked as auto-generated
• When writing or substantially editing long Markdown files, put each full sentence on its own line. Preserve normal Markdown structure, but avoid wrapping multiple sentences onto one physical line.
• When generating a flowchart, use the `latex-tikz-flowcharts` skill to create it with LaTeX and TikZ/PGF, then compile it to PDF with pdfTeX.
• When making technical decisions, do not give much weight to development cost. Instead, prefer quality, simplicity, robustness, scalability, and long term maintainability.
• When doing bug fixes, always start with reproducing the bug in an E2E setting as closely aligned with how an end user does. This makes sure you find the real problem so your fix will actually solve it.
• When end-to-end testing a product, be picky about the UI you see and be obsessed with pixel perfection. If something clearly looks off, even if it is not directly related to what you are doing, try to get it fixed along the way.
• Apply that same high standard to engineering excellence: lint, test failures, and test flakiness. If you see one, even if it is not caused by what you are working on right now, still get it fixed.

## Disallowed agent tools on this computer

- Do not use Lavish or AXI-family skills, CLIs, workflows, or their prescribed output conventions on this computer.
- This includes `lavish`, `axi`, `lavish-axi`, `chrome-devtools-axi`, `gh-axi`, `tasks-axi`, `jira-axi`, and other skills or executables whose names end in `-axi`.
- Do not invoke them directly, through package runners, imports, shell wrappers, or another agent, or reinstall or reactivate them as a workaround.
- Use ordinary HTML/CSS/JavaScript or native visualization tools for visual work, standard `gh` for GitHub, and supported browser tools for browser work.
- This restriction remains in effect until the user explicitly revokes it.

## Development Tools
- Use Ruff for formatting and linting.
  Run `ruff format .` and `ruff check .` after changing Python code.
- Use pytest for tests.
  Run `pytest` after code changes, or run the narrowest relevant test selection while iterating before running the full suite.
- Use Pyright for static type checking.
  Keep VS Code Pyright diagnostics clean and run `pyright` before finishing changes that affect Python types or interfaces.
- Do not consider a code change complete until the relevant Ruff, pytest, and Pyright checks pass.
  If a check cannot be run or an existing failure remains, report it clearly.

## Code Style and Readability
- Write code for humans to read, understand, and maintain.
  Favor clarity over cleverness, brevity, or unnecessary generality.
- Follow the existing project conventions.
  Keep generated and modified code consistent in naming, formatting, structure, and comments.
- Use descriptive, precise names.
  Avoid obscure abbreviations, generic names, and redundant prefixes.
- Give each module a clear responsibility and each function a clear purpose.
  Keep related logic together and separate distinct concerns.
- Keep control flow straightforward.
  Prefer early returns and shallow nesting.
  Make dependencies and side effects explicit.
- Introduce abstractions only when they simplify understanding or remove meaningful duplication.
  Avoid speculative extensibility, unnecessary wrappers, and excessive fragmentation.
- Use consistent formatting and the project's formatter.
  Separate logical steps with blank lines; avoid decorative separators and excessive whitespace.
- Write concise, natural comments that explain intent, assumptions, constraints, or non-obvious decisions.
  Do not narrate obvious code or describe the editing process.
- Add short docstrings where the purpose or contract is not obvious.
  Document inputs, outputs, side effects, and edge cases only when useful; avoid boilerplate.
- Keep comments accurate when changing code.
  Remove stale comments, commented-out code, and redundant explanations.
- Handle expected failures explicitly.
  Avoid silent fallbacks, broad exception handling, and defensive checks without a concrete reason.
- Keep changes focused.
  Before finishing, simplify confusing logic, remove unnecessary code, and check that names and comments make the result easy to follow.

## Personal skills

- By default, maintain personal skills in `~/github/personal-skills`.
- Before creating, editing, renaming or removing a personal skill, read that repository's `AGENTS.md` and follow its catalog, verification and commit workflow.
- Create skills with `node ~/github/personal-skills/scripts/create.mjs <name>` from any working directory, including when using skill-creator.
- Edit the repository source and let managed links expose it to clients.
- If the checkout is missing, report it instead of creating a standalone client copy.
- Keep provider skills with their provider, environment integrations in dotfiles and explicitly project-specific skills in their project.
- Keep credentials, session histories and private runtime data outside skill repositories.

## Seb's Opinions
When you are working on something that would benefit from being informed by Seb's viewpoints, read ~/OPINIONS.md to understand his views before proceeding.

## Voice Profile
When you are talking/posting on behalf of Seb using his identity, read ~/VOICE.md to see how Seb talks.
