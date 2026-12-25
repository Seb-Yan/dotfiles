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
