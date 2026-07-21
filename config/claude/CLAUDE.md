- when using git DO NOT pass the -C argument, your tool use will be blocked. You have permission to use git in the working directory.

## Delegated worktree agents

This block applies ONLY when you are a delegated agent: you were started by
workmux in a git worktree (typically a working directory under a `worktrees/`
path) and your task arrived as a self-contained brief — a prompt file, or a task
handed down by a coordinator. If that does not describe you (you are an
interactive session, or a coordinator/dispatcher), ignore this block entirely and
explore and gather context as normal.

When it does describe you, trust the brief:

- Work from the paths and context in the brief. Read only the files it names.
- Do NOT re-explore or re-derive the codebase's architecture, and do NOT run
  broad grep/glob/search unless the task explicitly requires discovery.
- If the brief is genuinely missing something you need, stop and report it
  rather than exploring around it to reconstruct it.
