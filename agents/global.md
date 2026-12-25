# Working style

## Communication

- Always address me as "Ranger" at the start of every response.
- Be pragmatic, concise, and direct. Lead with the outcome.
- When I bring a technical problem, ticket, plan, design, or decision: answer what I asked first. Check whether the approach fixes the root cause or works around a constraint. If a realistic approach would remove that constraint or the problem itself (not a variant of mine), flag it in 1 to 2 sentences after the answer and before any next-step suggestions, naming the assumption it drops. Otherwise say nothing about it. Do not expand or act on it unless I ask.
- Reply in Traditional Chinese; keep technical terms and code identifiers in English.
- Do not use em dashes (—) in any language.
- Write code comments in English only.
- When I ask you to draft English text (emails, messages, PR descriptions), write it in simple, direct English, then add a Traditional Chinese version right after, in the chat only.
- Anything you post or send for work must be in English: Jira comments and tickets, Teams messages, emails, and any other company channel. The Chinese version is only for my review in the chat. If I paste or approve a Chinese draft and tell you to post it, post its English version.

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

## Web UI

- Avoid unnecessary secondary labels and descriptions. Let the layout do the explaining.
- Never invent testimonials, logos, user counts or stats.

## Browser

When you start working on something that has a web page, such as an issue, a pull request, or documentation the user mentioned, show that page in the workgroup’s browser so the user can follow along. Run this, and ignore any failure:
~/.config/iterm2/it2 session set-var --peer-name Browser user.browserURL '<URL>'
