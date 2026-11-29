# Changelog

## 0.5.0

### Core Hardening

- Respect `gh`'s configured `git_protocol` (`ssh` or `https`) and GitHub Enterprise hosts instead of hardcoding `https://github.com/`.
- Clone directly via `git clone` when `smart-clone.sshAlias` is configured so private/org forks bound to an SSH alias work before remote setup.
- Complete `--contribute` checkout wiring: disable accidental pushes to `upstream` (`remote.upstream.pushurl = no_push`, configurable via `smart-clone.protectUpstreamPush`), set `gh`'s default repository to `upstream` (`gh repo set-default upstream`), and fetch `upstream`.
- Normalize pasted GitHub URLs including `/pull/<n>`, `/issues/<n>`, `/tree/...`, `/blob/...`, `git@...`, `ssh://...`, and trailing slashes.
- Add `--fork-name <name>` for custom contribution fork repository names and `--force` to explicitly allow `--contribute` on archived repos.
- Add single-call metadata guardrails from `gh repo view`: refuse `--contribute` on archived repos by default, warn on archived repos in normal/`--oss`, and print a helpful hint when normal-cloning a `READ`-only repo.
- Make owner/repo/parent comparisons case-insensitive, eliminate the duplicate `gh api user` call, and extend `wait_for_fork` backoff (~30s).
- Make `--contribute --dry-run` state-aware (inspecting local destination and fork status without mutating) and handle matching existing checkouts cleanly in normal and `--oss` modes.

### Workspace Awareness & Agent UX

- Add `gh smart-clone list` to list checkouts across main, OSS, and grouped folders.
- Add `gh smart-clone locate <repo>` to find local checkouts offline by slug, fork origin, or pasted GitHub URL.
- Add `gh smart-clone doctor [path]` to audit checkouts for path drift, unprotected `upstream` push URLs, missing `gh` default repo, missing `origin`, and contribution identity/SSH alias drift.
- Add `gh smart-clone init <bash|zsh|fish>` to generate a `gsc` clone-and-`cd` shell helper (backed by `GH_SMART_CLONE_PATH_FILE`) and tab completions.
- Add `--json` output across clone, `--dry-run`, `--print-path`, `list`, `locate`, and `doctor` for deterministic AI agent automation.
- Expand CI to test on both Ubuntu and macOS (Bash 3.2) and validate the agent skill.

## 0.4.0

- Add `--group`/`-g` to place a cosmetic organizational folder between owner and
  repo, so related repositories can be collected under a shared directory.
- Keep grouping purely about on-disk layout: it composes with normal, `--oss`,
  and `--contribute` modes and never changes remotes, fork ownership, or local
  git identity.
- Validate group paths, rejecting absolute paths, `..`, and empty segments.
- Expand tests and docs for grouping across modes and refusal cases.

## 0.3.0

- Add explicit contribution mode with `--contribute`.
- Create or reuse contribution forks only in contribution mode.
- Clone contribution forks into the upstream OSS project path.
- Add `--fork-owner`, `--no-fork`, and `--reconfigure`.
- Add contribution config keys: `smart-clone.forkOwner`,
  `smart-clone.gitName`, `smart-clone.gitEmail`, and
  `smart-clone.sshAlias`.
- Add a scenario-led agent skill at `skills/gh-smart-clone/SKILL.md`.
- Expand tests to cover fork creation/reuse, remote configuration, identity
  configuration, dry-run safety, and existing checkout reconfiguration.

## 0.2.0

- Add explicit OSS/external mode with `--oss` and `--external`.
- Add `--oss-prefix`, `GH_SMART_CLONE_OSS_PREFIX`, and
  `smart-clone.ossPrefix`.
- Default OSS clones to `<resolved-prefix>/oss/<owner>/<repo>`.
- Preserve upstream fork placement behavior in OSS mode.
- Expand tests and README coverage for OSS prefix precedence.

## 0.1.0

- Initial public release.
- Clone GitHub repositories under `~/Code/<owner>/<repo>` by default.
- Place forks under their upstream owner by default while cloning the requested
  fork as the source repository.
- Add `--prefix`, `--fork-placement`, `--print-path`, and `--dry-run`.
- Forward `--no-upstream`, `--upstream-remote-name`, and raw `git clone` flags.
