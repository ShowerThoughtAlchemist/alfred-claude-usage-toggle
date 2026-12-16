# AGENTS.md

Shared rules for any agent working in this repo. Claude reads this file through CLAUDE.md.

## Git-ignored output in worktrees

- In a git worktree, git-ignored files you make (videos, renders, exports) stay in the worktree's folder. Merging carries only tracked files, so they never reach the main copy of the repo, and they are lost when the worktree is deleted.
- So when you work in a worktree, save every git-ignored output to the main copy instead, at the same relative path. The main copy is the parent folder of `git rev-parse --path-format=absolute --git-common-dir`. For example, `ads/<project>/videos/clip.mp4` goes to `<main copy>/ads/<project>/videos/clip.mp4`. Create folders as needed.
- Work the path out with that command each time: `dirname "$(git rev-parse --path-format=absolute --git-common-dir)"`. Never hard-code a path for a project or a machine.
- You are in a worktree when `git rev-parse --path-format=absolute --git-dir` and `--git-common-dir` give different answers. In the main copy, save as usual.
- This is for results meant to be kept. Dependencies, caches and build folders the worktree needs to run stay in the worktree.
- If a sandbox or permission prompt blocks the write to the main copy, say so and give the path you meant to use. Never leave an output only in the worktree without saying.
