---
name: gh-smart-clone
description: Set up, clone, locate, audit, and configure GitHub repositories with canonical workspace semantics—choosing between first-party, external OSS inspection (--oss), and fork-based contribution (--contribute), managing origin/upstream remotes, local git identity, and grouping related repos. Use whenever cloning a GitHub URL or PR/issue link, checking out external OSS code, creating or reusing a fork, finding an existing local checkout, or verifying remotes and identity before editing or pushing.
---

# gh-smart-clone

## Overview

Use `gh smart-clone` as the default GitHub checkout and workspace tool when it is installed. It encodes a path taxonomy that helps agents avoid confusing project identity, fork ownership, and write authority.

The local path communicates what kind of work a checkout represents. Remotes communicate where pulls and pushes go. Do not use raw `git clone` or `gh repo clone` for GitHub repositories unless the user explicitly wants that lower-level behavior, the repo is not on GitHub, or `gh-smart-clone` is unavailable.

Pass `--json` when you need deterministic machine-readable output (`destination`, `mode`, `canonical`, `origin`, `upstream`, `warnings`, `findings`).

## Mode Selection

| User intent | Command | Path | Mutates GitHub? |
| --- | --- | --- | --- |
| Find an existing local checkout | `gh smart-clone locate --json OWNER/REPO` | Existing path (including `--group` / `oss/`) | No |
| Inspect workspace or verify remotes | `gh smart-clone doctor --json [path]` | Read-only audit | No |
| First-party or maintained repo | `gh smart-clone OWNER/REPO` | `~/Code/OWNER/REPO` | No |
| External OSS inspection / debugging | `gh smart-clone --oss OWNER/REPO` | `~/Code/oss/OWNER/REPO` | No |
| External OSS contribution (PR via fork) | `gh smart-clone --contribute OWNER/REPO` | `~/Code/oss/UPSTREAM/REPO` | Yes (fork) |
| Promote an existing OSS checkout to contribute | `gh smart-clone --contribute --reconfigure OWNER/REPO` | Existing `oss/` path | Yes (fork) |
| Organize related repos together | Add `--group <name>` to any mode | `.../<owner>/<group>/<repo>` | Same as mode |

You can pass `OWNER/REPO`, SSH URLs, or pasted browser URLs (including `/pull/123`, `/issues/45`, and `/tree/...`); `gh smart-clone` normalizes them automatically.

## Scenario Guide

### Locate Before Cloning

When unsure if a repository is already on disk (including inside `oss/` or a `--group` folder), check first without hitting the network:

```sh
gh smart-clone locate --json OWNER/REPO
gh smart-clone list --json
```

### First-party or Maintained Repo

Use normal mode when the repository belongs to the user, their organization, or a project they maintain as first-party work.

```sh
gh smart-clone OWNER/REPO
```

This places the checkout under the main code workspace, usually:

```text
~/Code/OWNER/REPO
```

Use this mode for ordinary owned repositories, company repositories, and repos the user treats as part of their primary workspace. It must not create forks. Re-running it on an already-cloned matching repo succeeds cleanly without overwriting remotes.

### External OSS Inspection

Use `--oss` when the user wants to read, inspect, debug, run, or reference an external project without setting up a contribution fork.

```sh
gh smart-clone --oss OWNER/REPO
```

This keeps external work under the OSS boundary:

```text
~/Code/oss/OWNER/REPO
```

The `oss/` segment is a workflow boundary, not merely a tidy folder name. It tells future agents: "this is external code; be careful about authority and assumptions."

### External OSS Contribution

Use `--contribute` only when the user intends to make changes that may be submitted through a fork.

```sh
gh smart-clone --contribute OWNER/REPO
```

This mode may create GitHub state by creating or reusing a fork. It clones the fork as `origin` (respecting `gh`'s `git_protocol` or `smart-clone.sshAlias`), places the checkout under the upstream OSS project path, configures `upstream` to the original project with `no_push` protection by default, runs `gh repo set-default upstream`, and fetches `upstream`.

Expected shape:

```text
path:          ~/Code/oss/UPSTREAM_OWNER/REPO
origin:        fork owner push remote
upstream:      upstream project pull remote (push disabled by default)
gh default:    upstream
```

If the user passes an existing fork, treat the parent as the canonical upstream project when possible. The fork owner is a push mechanism, not the project identity. Use `--fork-name <name>` if the contribution fork uses a custom repository name.

`--contribute` refuses archived repositories by default (pass `--force` only if the user explicitly wants to proceed).

### Existing Checkout & Promotion

If the destination already exists in `--contribute` mode, do not silently reclone over it or mutate remotes. Inspect it first:

```sh
gh smart-clone doctor /path/to/checkout
```

When promoting an existing `--oss` inspection checkout into a contribution checkout—or repairing drifted contribution remotes/identity—use explicit `--reconfigure`:

```sh
gh smart-clone --contribute --reconfigure OWNER/REPO
```

Preview with `--contribute --dry-run OWNER/REPO` (add `--json` for structured output) first when unsure; `--dry-run` checks local existence and fork state without mutating GitHub or disk, whereas `--json` alone only changes output formatting.

### Grouping Related Repos

Use `--group <name>` when the user wants several related repositories collected under one organizational folder instead of scattered directly under the owner. The group is a cosmetic directory segment placed between owner and repo; it does not change remotes, fork ownership, or local git identity.

```sh
gh smart-clone --group illo tmchow/illo-website
gh smart-clone --group illo tmchow/illo-skill
gh smart-clone --group illo tmchow/illo-characters
```

Result:

```text
~/Code/tmchow/illo/illo-website
~/Code/tmchow/illo/illo-skill
~/Code/tmchow/illo/illo-characters
```

The group folder is plain organization, not a checkout: it is never itself a git repository and never gets remotes. Grouping is explicit because it cannot be safely inferred. Do not assume a shared name prefix (`illo-*`) implies a group; only group when the user asks to. `--group` composes with every mode, so `--oss --group vendor` and `--contribute --group vendor` place the grouped folder under the correct root and upstream path.

## Operating Principles

- Prefer `gh smart-clone` for GitHub clone, lookup, and fork setup whenever it is installed.
- Check `gh smart-clone locate` before cloning if the repo may already be checked out locally.
- Keep project identity in the owner/repo path. For forks, the path should usually name the upstream project.
- Keep work relationship in the root. Main workspace means first-party/maintained work; `oss/` means external work.
- Treat fork creation as a side effect. Only `--contribute` may create or reuse a fork for contribution setup.
- Use `--oss` for inspection. Do not create forks just because a repo is external.
- Treat `--group` as cosmetic. It only organizes checkouts on disk; it never changes identity, remotes, or authority, and it is used only when the user asks to group repos.
- Verify remotes, upstream push protection, `gh` default repo, and local git identity before editing, committing, or pushing in contribution checkouts.
- Fail or ask before changing an existing checkout unless `--reconfigure` is explicit.

## Setup Philosophy

The extension is config-driven and composes with `gh` (`gh auth switch`, `gh config set git_protocol`) and `git` (`includeIf "gitdir:~/Code/oss/"`). Do not hardcode a person's account, name, email, or SSH alias in public automation.

Relevant user-level configuration:

```sh
git config --global smart-clone.prefix ~/Code
git config --global smart-clone.ossPrefix ~/Code/oss
git config --global smart-clone.forkOwner OWNER_OR_ORG
git config --global smart-clone.gitName "Example Name"
git config --global smart-clone.gitEmail person@example.com
git config --global smart-clone.sshAlias github.com-work
git config --global smart-clone.protectUpstreamPush true
```

Use `--fork-owner OWNER_OR_ORG` for one-off contribution workflows. If the fork owner differs from the authenticated `gh` user, the extension treats it as an organization fork target.

## Verification

After contribution setup and before editing or pushing, verify:

```sh
gh smart-clone doctor /path/to/checkout
git -C /path/to/checkout remote -v
git -C /path/to/checkout config user.name
git -C /path/to/checkout config user.email
gh auth status
```

Confirm these facts:

- The checkout path is under the intended first-party or `oss/` root.
- `origin` points to the intended fork or owned repository.
- `upstream` points to the original project for contribution checkouts, with push disabled (`no_push`) and set as `gh`'s default repository.
- The authenticated GitHub account and local git identity match the work context.
- Existing checkout changes were made only through explicit `--reconfigure`.

## Common Pitfalls

- Cloning a contribution fork under the fork owner's path instead of the upstream project path.
- Re-cloning a repository that already exists inside `oss/` or a `--group` folder instead of checking `gh smart-clone locate`.
- Using `--oss` when the user actually intends to contribute through a fork; use `--contribute` (or `--contribute --reconfigure` to promote an existing `--oss` checkout).
- Creating forks during inspection tasks. Fork creation belongs only to contribution mode.
- Pushing with the wrong GitHub account or SSH alias, or pushing directly to `upstream`.
- Mutating an existing checkout's remotes without explicit reconfiguration intent.
- Reusing a fork whose parent is not the requested upstream project.
