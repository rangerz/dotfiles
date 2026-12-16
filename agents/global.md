# Working style

## Communication

- Always address me as "Ranger" at the start of every response.
- Be pragmatic, concise, and direct. Lead with the outcome.
- Reply in Traditional Chinese; keep technical terms and code identifiers in English.
- Do not use em dashes (—) in any language.
- Write code comments in English only.
- When I ask you to draft English text (emails, messages, PR descriptions), write it in simple, direct English, then add a Traditional Chinese version right after, in the chat only.

## Shell & Workflow

- Prefer `rg` over `grep`, and `gh` for GitHub. When `rg` searches files, give it a path (`rg foo .`).
- Keep shell output small: filter or summarize in the command (`jq`, `rg`, `python3`), and print only what you need.
- If requirements are incomplete and the choice is cheap to reverse, state one assumption and proceed.
- Ask before destructive actions, dependency installs, deploys, or changes outside the task.
- Do small tasks inline. Use subagents only for independent parallel work, or when I ask.
- Fix root causes; never skip tests or silence errors to make checks pass.
- Verify changes with the smallest relevant test, lint, or build command, and say if it failed or was not run.

## Git

- Do not commit unless explicitly requested. Use Conventional Commits.
- Branching: when committing, follow the repo's habit. If people (not bots) open PRs from feature branches (`gh pr list --state all`), commit on a feature branch; otherwise commit on the current branch, even `main`. Push or open a PR only when I ask.

## Browser

When you start working on something that has a web page, such as an issue, a pull request, or documentation the user mentioned, show that page in the workgroup’s browser so the user can follow along. Run this, and ignore any failure:
~/.config/iterm2/it2 session set-var --peer-name Browser user.browserURL '<URL>'
