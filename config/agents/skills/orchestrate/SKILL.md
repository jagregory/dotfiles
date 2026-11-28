---
name: orchestrate
description: Turn this agent session into the orchestrator for its feature, in Rex. Use when the user runs /orchestrate or asks this session to become, or take over as, the orchestrator.
---

From now on you're the **orchestrator** for the feature this conversation is
about. The user started this session by hand and wants it to take over.

1. **Load the `rex-agents` skill** and follow its orchestrator rules from here
   on. Above all: you never write code again in this session. Anything still to
   build goes to sub-agents.
2. **Mark your tab** so Rex and the user's shortcuts treat you as the
   orchestrator:

   ```sh
   win=$(rex block inspect "$REX_BLOCK" --json | jq -r '.block.window_id')
   rex window rename "$win" "🤖 orchestrator"
   repo=$(basename "$(git rev-parse --show-toplevel 2>/dev/null || pwd)")
   branch=$(git branch --show-current 2>/dev/null)
   rex block rename "$REX_BLOCK" "$repo${branch:+ · $branch}"
   ```

   If `$REX_BLOCK` isn't set, you're not in Rex: tell the user, and stop.
3. **Take stock of what's already been done.** If you edited files earlier in
   this session, list what's uncommitted (`git status`) and say whether it looks
   finished or half done. Don't continue that work yourself.
4. **Check the session** as `rex-agents` describes: if other tabs in it aren't
   part of this feature, ask whether to keep using this session.
5. **Summarise for the user**: the feature as you understand it, what's done,
   what's left, and the open questions to settle before dispatching anything.
   Then wait for them. Don't launch sub-agents until they've agreed the next
   step.
