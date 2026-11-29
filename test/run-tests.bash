#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
EXT="$ROOT/gh-smart-clone"

tmpdir=""
failures=0

SHARED_REMOTES="$(mktemp -d)"
trap 'rm -rf "$SHARED_REMOTES"' EXIT

create_bare_repo_with_commit() {
  local bare_path="$1"
  local seed="$SHARED_REMOTES/seed-$$-$RANDOM"
  mkdir -p "$(dirname "$bare_path")" "$seed"
  git init --bare -q "$bare_path"
  git -C "$seed" init -q
  git -C "$seed" config user.name "Test Seed"
  git -C "$seed" config user.email "seed@example.com"
  git -C "$seed" checkout -q -b main
  printf 'hello\n' >"$seed/README.md"
  git -C "$seed" add README.md
  git -C "$seed" commit -q -m "initial"
  git -C "$seed" remote add origin "$bare_path"
  git -C "$seed" push -q origin main
  git -C "$bare_path" symbolic-ref HEAD refs/heads/main
  rm -rf "$seed"
}

create_bare_repo_with_commit "$SHARED_REMOTES/anthropics/claude-code.git"
create_bare_repo_with_commit "$SHARED_REMOTES/tmchow/claude-code.git"
create_bare_repo_with_commit "$SHARED_REMOTES/tmchow/my-claude-code.git"
create_bare_repo_with_commit "$SHARED_REMOTES/octo-org/claude-code.git"
create_bare_repo_with_commit "$SHARED_REMOTES/acme/widget.git"
create_bare_repo_with_commit "$SHARED_REMOTES/tmchow/widget.git"

setup() {
  tmpdir="$(cd "$(mktemp -d)" && pwd -P)"
  mkdir -p "$tmpdir/bin" "$tmpdir/home"

  cat >"$tmpdir/bin/gh" <<'FAKE_GH'
#!/usr/bin/env bash
set -euo pipefail

if [[ "${1:-}" == "config" && "${2:-}" == "get" && "${3:-}" == "git_protocol" ]]; then
  if [[ -n "${GH_FAKE_LOG:-}" ]]; then
    printf 'gh %s\n' "$*" >>"$GH_FAKE_LOG"
  fi
  printf '%s\n' "${GH_FAKE_GIT_PROTOCOL:-https}"
  exit 0
fi

if [[ "${1:-}" == "repo" && "${2:-}" == "set-default" ]]; then
  if [[ -n "${GH_FAKE_LOG:-}" ]]; then
    printf 'gh %s\n' "$*" >>"$GH_FAKE_LOG"
  fi
  target="${3:-upstream}"
  git config "remote.${target}.gh-resolved" base
  exit 0
fi

if [[ "${1:-}" == "repo" && "${2:-}" == "view" ]]; then
  if [[ -n "${GH_FAKE_LOG:-}" ]]; then
    printf 'gh %s [GH_HOST=%s]\n' "$*" "${GH_HOST:-}" >>"$GH_FAKE_LOG"
  fi
  repo="$3"
  perm="${GH_FAKE_PERMISSION:-READ}"
  archived="${GH_FAKE_ARCHIVED:-false}"
  case "$repo" in
    tmchow/foo)
      printf 'tmchow/foo|false||ADMIN|%s\n' "$archived"
      ;;
    alice/alice)
      printf 'alice/alice|false||ADMIN|%s\n' "$archived"
      ;;
    tmchow/.github)
      printf 'tmchow/.github|false||ADMIN|%s\n' "$archived"
      ;;
    acme/widget)
      printf 'acme/widget|false||%s|%s\n' "$perm" "$archived"
      ;;
    EveryInc/compound-engineering-plugin)
      printf 'EveryInc/compound-engineering-plugin|false||READ|%s\n' "$archived"
      ;;
    tmchow/orca)
      printf 'tmchow/orca|true|stablyai/orca|ADMIN|%s\n' "${GH_FAKE_FORK_ARCHIVED:-false}"
      ;;
    stablyai/orca)
      printf 'stablyai/orca|false||%s|%s\n' "$perm" "$archived"
      ;;
    anthropics/claude-code)
      printf 'anthropics/claude-code|false||%s|%s\n' "$perm" "$archived"
      ;;
    tmchow/claude-code|TmChow/claude-code)
      if [[ "${GH_FAKE_BAD_FORK:-}" == "1" ]]; then
        printf 'tmchow/claude-code|true|other/claude-code|ADMIN|false\n'
      elif [[ "${GH_FAKE_NONFORK:-}" == "1" ]]; then
        printf 'tmchow/claude-code|false||ADMIN|false\n'
      elif [[ "${GH_FAKE_FORK_EXISTS:-}" == "1" || -s "${GH_FAKE_STATE:-/dev/null}" ]]; then
        printf 'tmchow/claude-code|true|anthropics/claude-code|ADMIN|false\n'
      else
        printf 'unknown repo %s\n' "$repo" >&2
        exit 1
      fi
      ;;
    tmchow/my-claude-code)
      if [[ "${GH_FAKE_FORK_EXISTS:-}" == "1" || -s "${GH_FAKE_STATE:-/dev/null}" ]]; then
        printf 'tmchow/my-claude-code|true|anthropics/claude-code|ADMIN|false\n'
      else
        printf 'unknown repo %s\n' "$repo" >&2
        exit 1
      fi
      ;;
    octo-org/claude-code)
      if [[ "${GH_FAKE_FORK_EXISTS:-}" == "1" || -s "${GH_FAKE_STATE:-/dev/null}" ]]; then
        printf 'octo-org/claude-code|true|anthropics/claude-code|ADMIN|false\n'
      else
        printf 'unknown repo %s\n' "$repo" >&2
        exit 1
      fi
      ;;
    ghe.corp.example/acme/widget)
      printf 'acme/widget|false||%s|%s\n' "$perm" "$archived"
      ;;
    ghe.corp.example/tmchow/widget)
      if [[ "${GH_FAKE_FORK_EXISTS:-}" == "1" || -s "${GH_FAKE_STATE:-/dev/null}" ]]; then
        printf 'tmchow/widget|true|acme/widget|ADMIN|false\n'
      else
        printf 'unknown repo %s\n' "$repo" >&2
        exit 1
      fi
      ;;
    https://github.com/tmchow/orca)
      printf 'tmchow/orca|true|stablyai/orca|ADMIN|false\n'
      ;;
    *)
      printf 'unknown repo %s\n' "$repo" >&2
      exit 1
      ;;
  esac
  exit 0
fi

if [[ "${1:-}" == "repo" && "${2:-}" == "fork" ]]; then
  if [[ -n "${GH_FAKE_LOG:-}" ]]; then
    printf 'gh %s\n' "$*" >>"$GH_FAKE_LOG"
  fi
  printf '%s\n' "$3" >"${GH_FAKE_STATE:?}"
  printf 'forked\t%s\n' "$3"
  exit 0
fi

if [[ "${1:-}" == "repo" && "${2:-}" == "clone" ]]; then
  if [[ -n "${GH_FAKE_LOG:-}" ]]; then
    printf 'gh %s\n' "$*" >>"$GH_FAKE_LOG"
  fi
  source_repo="$3"
  destination="$4"
  printf 'clone'
  shift 2
  for arg in "$@"; do
    printf '\t%s' "$arg"
  done
  printf '\n'
  mkdir -p "$destination"
  git -C "$destination" init -q
  if [[ "$source_repo" == */*/* ]]; then
    host="${source_repo%%/*}"
    slug="${source_repo#*/}"
    git -C "$destination" remote add origin "https://$host/$slug.git"
  else
    git -C "$destination" remote add origin "https://github.com/$source_repo.git"
  fi
  exit 0
fi

if [[ "${1:-}" == "api" && "${2:-}" == "user" ]]; then
  if [[ -n "${GH_FAKE_LOG:-}" ]]; then
    printf 'gh %s\n' "$*" >>"$GH_FAKE_LOG"
  fi
  printf '%s\n' "${GH_FAKE_LOGIN:-tmchow}"
  exit 0
fi

printf 'unexpected gh command: %s\n' "$*" >&2
exit 1
FAKE_GH
  chmod +x "$tmpdir/bin/gh"
}

teardown() {
  if [[ -n "$tmpdir" && -d "$tmpdir" ]]; then
    rm -rf "$tmpdir"
  fi
}

run_ext() {
  PATH="$tmpdir/bin:$PATH" \
    HOME="$tmpdir/home" \
    GH_FAKE_LOG="$tmpdir/gh.log" \
    GH_FAKE_STATE="$tmpdir/state" \
    GIT_CONFIG_COUNT=4 \
    GIT_CONFIG_KEY_0="url.$SHARED_REMOTES/.insteadOf" \
    GIT_CONFIG_VALUE_0="https://github.com/" \
    GIT_CONFIG_KEY_1="url.$SHARED_REMOTES/.insteadOf" \
    GIT_CONFIG_VALUE_1="git@github.com:" \
    GIT_CONFIG_KEY_2="url.$SHARED_REMOTES/.insteadOf" \
    GIT_CONFIG_VALUE_2="git@github.com-work:" \
    GIT_CONFIG_KEY_3="url.$SHARED_REMOTES/.insteadOf" \
    GIT_CONFIG_VALUE_3="https://ghe.corp.example/" \
    "$EXT" "$@"
}

run_ext_with_status() {
  set +e
  run_ext "$@" >"$tmpdir/stdout" 2>"$tmpdir/stderr"
  local status=$?
  set -e
  printf '%s\n' "$status"
}

assert_eq() {
  local expected="$1"
  local actual="$2"
  local message="$3"
  if [[ "$actual" != "$expected" ]]; then
    printf 'not ok - %s\n' "$message"
    printf '  expected: %s\n' "$expected"
    printf '  actual:   %s\n' "$actual"
    failures=$((failures + 1))
  else
    printf 'ok - %s\n' "$message"
  fi
}

assert_contains() {
  local haystack="$1"
  local needle="$2"
  local message="$3"
  if [[ "$haystack" != *"$needle"* ]]; then
    printf 'not ok - %s\n' "$message"
    printf '  expected to contain: %s\n' "$needle"
    printf '  actual: %s\n' "$haystack"
    failures=$((failures + 1))
  else
    printf 'ok - %s\n' "$message"
  fi
}

assert_not_contains() {
  local haystack="$1"
  local needle="$2"
  local message="$3"
  if [[ "$haystack" == *"$needle"* ]]; then
    printf 'not ok - %s\n' "$message"
    printf '  expected not to contain: %s\n' "$needle"
    printf '  actual: %s\n' "$haystack"
    failures=$((failures + 1))
  else
    printf 'ok - %s\n' "$message"
  fi
}

assert_valid_json() {
  local payload="$1"
  local message="$2"
  if command -v python3 >/dev/null 2>&1; then
    if printf '%s' "$payload" | python3 -c 'import json, sys; json.load(sys.stdin)' 2>/dev/null; then
      printf 'ok - %s\n' "$message"
    else
      printf 'not ok - %s\n' "$message"
      printf '  invalid json: %s\n' "$payload"
      failures=$((failures + 1))
    fi
  else
    printf 'ok - %s (python3 unavailable, skipped parser check)\n' "$message"
  fi
}

test_skill_frontmatter_is_agent_trigger_ready() {
  local skill="$ROOT/skills/gh-smart-clone/SKILL.md"
  local first_line description body
  first_line="$(sed -n '1p' "$skill")"
  description="$(sed -n '3p' "$skill")"
  body="$(sed -n '5,$p' "$skill")"

  assert_eq "---" "$first_line" "skill starts with YAML frontmatter"
  assert_contains "$(sed -n '1,4p' "$skill")" "name: gh-smart-clone" "skill frontmatter names skill"
  assert_contains "$description" "clone" "skill description mentions cloning"
  assert_contains "$description" "fork" "skill description mentions forks"
  assert_contains "$description" "GitHub" "skill description mentions GitHub"
  assert_not_contains "$(cat "$skill")" "TODO" "skill does not contain template TODOs"
  assert_contains "$body" "First-party or Maintained Repo" "skill body explains first-party scenario"
  assert_contains "$body" "External OSS Inspection" "skill body explains oss inspection scenario"
  assert_contains "$body" "External OSS Contribution" "skill body explains contribution scenario"
}

test_normal_repo_uses_owner_path() {
  setup
  local output
  output="$(run_ext --print-path tmchow/foo)"
  assert_eq "$tmpdir/home/Code/tmchow/foo" "$output" "normal repo prints owner/repo path"
  teardown
}

test_org_repo_uses_org_path() {
  setup
  local output
  output="$(run_ext --print-path EveryInc/compound-engineering-plugin)"
  assert_eq "$tmpdir/home/Code/EveryInc/compound-engineering-plugin" "$output" "org repo prints org/repo path"
  teardown
}

test_fork_defaults_to_upstream_path() {
  setup
  local output
  output="$(run_ext --print-path tmchow/orca)"
  assert_eq "$tmpdir/home/Code/stablyai/orca" "$output" "fork prints upstream owner/repo path"
  teardown
}

test_fork_can_use_fork_path() {
  setup
  local output
  output="$(run_ext --fork-placement fork --print-path tmchow/orca)"
  assert_eq "$tmpdir/home/Code/tmchow/orca" "$output" "fork placement can be forced to fork owner"
  teardown
}

test_prefix_flag_changes_root() {
  setup
  local output
  output="$(run_ext --prefix "$tmpdir/dev" --print-path tmchow/orca)"
  assert_eq "$tmpdir/dev/stablyai/orca" "$output" "prefix flag changes clone root"
  teardown
}

test_prefix_env_changes_root() {
  setup
  local output
  output="$(GH_SMART_CLONE_PREFIX="$tmpdir/src" run_ext --print-path tmchow/foo)"
  assert_eq "$tmpdir/src/tmchow/foo" "$output" "prefix env changes clone root"
  teardown
}

test_git_config_prefix_changes_root() {
  setup
  local output
  git config --file "$tmpdir/gitconfig" smart-clone.prefix "$tmpdir/repos"
  output="$(GIT_CONFIG_GLOBAL="$tmpdir/gitconfig" run_ext --print-path tmchow/foo)"
  assert_eq "$tmpdir/repos/tmchow/foo" "$output" "git config prefix changes clone root"
  teardown
}

test_oss_mode_uses_prefix_oss_root() {
  setup
  local output
  output="$(run_ext --oss --print-path EveryInc/compound-engineering-plugin)"
  assert_eq "$tmpdir/home/Code/oss/EveryInc/compound-engineering-plugin" "$output" "oss mode defaults to normal prefix plus oss"
  teardown
}

test_external_alias_uses_oss_root() {
  setup
  local output
  output="$(run_ext --external --print-path tmchow/foo)"
  assert_eq "$tmpdir/home/Code/oss/tmchow/foo" "$output" "external alias uses oss root"
  teardown
}

test_oss_mode_respects_normal_prefix() {
  setup
  local output
  output="$(GH_SMART_CLONE_PREFIX="$tmpdir/src" run_ext --oss --print-path tmchow/foo)"
  assert_eq "$tmpdir/src/oss/tmchow/foo" "$output" "oss mode appends oss to resolved normal prefix"
  teardown
}

test_oss_prefix_flag_overrides_oss_root_and_implies_oss_mode() {
  setup
  local output
  output="$(run_ext --oss-prefix "$tmpdir/external" --print-path tmchow/foo)"
  assert_eq "$tmpdir/external/tmchow/foo" "$output" "oss prefix flag overrides root and implies oss mode"
  teardown
}

test_oss_prefix_env_overrides_git_config() {
  setup
  local output
  git config --file "$tmpdir/gitconfig" smart-clone.ossPrefix "$tmpdir/config-oss"
  output="$(GIT_CONFIG_GLOBAL="$tmpdir/gitconfig" GH_SMART_CLONE_OSS_PREFIX="$tmpdir/env-oss" run_ext --oss --print-path tmchow/foo)"
  assert_eq "$tmpdir/env-oss/tmchow/foo" "$output" "oss prefix env overrides git config"
  teardown
}

test_oss_prefix_git_config_overrides_default() {
  setup
  local output
  git config --file "$tmpdir/gitconfig" smart-clone.ossPrefix "$tmpdir/config-oss"
  output="$(GIT_CONFIG_GLOBAL="$tmpdir/gitconfig" run_ext --oss --print-path tmchow/foo)"
  assert_eq "$tmpdir/config-oss/tmchow/foo" "$output" "oss prefix git config overrides default oss root"
  teardown
}

test_oss_prefix_flag_overrides_env_and_config() {
  setup
  local output
  git config --file "$tmpdir/gitconfig" smart-clone.ossPrefix "$tmpdir/config-oss"
  output="$(GIT_CONFIG_GLOBAL="$tmpdir/gitconfig" GH_SMART_CLONE_OSS_PREFIX="$tmpdir/env-oss" run_ext --oss-prefix "$tmpdir/flag-oss" --print-path tmchow/foo)"
  assert_eq "$tmpdir/flag-oss/tmchow/foo" "$output" "oss prefix flag overrides env and config"
  teardown
}

test_group_inserts_segment_between_owner_and_repo() {
  setup
  local output
  output="$(run_ext --group illo --print-path tmchow/foo)"
  assert_eq "$tmpdir/home/Code/tmchow/illo/foo" "$output" "group inserts a folder between owner and repo"
  teardown
}

test_group_short_flag_works() {
  setup
  local output
  output="$(run_ext -g illo --print-path tmchow/foo)"
  assert_eq "$tmpdir/home/Code/tmchow/illo/foo" "$output" "short -g flag groups the checkout"
  teardown
}

test_group_composes_with_oss_mode() {
  setup
  local output
  output="$(run_ext --oss --group vendor --print-path tmchow/foo)"
  assert_eq "$tmpdir/home/Code/oss/tmchow/vendor/foo" "$output" "group composes with oss root"
  teardown
}

test_group_composes_with_contribute_path() {
  setup
  local output log
  output="$(run_ext --contribute --group vendor --print-path anthropics/claude-code)"
  log="$(cat "$tmpdir/gh.log")"
  assert_eq "$tmpdir/home/Code/oss/anthropics/vendor/claude-code" "$output" "group composes with contribute upstream path"
  assert_not_contains "$log" "repo fork" "contribute group print-path does not create fork"
  teardown
}

test_group_allows_nested_segments() {
  setup
  local output
  output="$(run_ext --group a/b --print-path tmchow/foo)"
  assert_eq "$tmpdir/home/Code/tmchow/a/b/foo" "$output" "group allows nested subfolders"
  teardown
}

test_group_dry_run_reports_group() {
  setup
  local output
  output="$(run_ext --dry-run --group illo tmchow/foo)"
  assert_contains "$output" "group: illo" "dry run reports the group segment"
  assert_contains "$output" "destination: $tmpdir/home/Code/tmchow/illo/foo" "dry run destination includes group"
  teardown
}

test_group_contribute_dry_run_reports_group() {
  setup
  local output log
  output="$(run_ext --contribute --dry-run --group vendor anthropics/claude-code)"
  log="$(cat "$tmpdir/gh.log")"
  assert_contains "$output" "group: vendor" "contribute dry run reports the group segment"
  assert_contains "$output" "destination: $tmpdir/home/Code/oss/anthropics/vendor/claude-code" "contribute dry run destination includes group"
  assert_not_contains "$log" "repo fork" "contribute dry run with group does not create fork"
  teardown
}

test_group_rejects_parent_traversal() {
  setup
  local status stderr
  status="$(run_ext_with_status --group ../escape --print-path tmchow/foo)"
  stderr="$(cat "$tmpdir/stderr")"
  assert_eq "1" "$status" "group with .. is rejected"
  assert_contains "$stderr" "must not contain a '..' path segment" "group traversal error is explicit"
  teardown
}

test_group_rejects_absolute_path() {
  setup
  local status stderr
  status="$(run_ext_with_status --group /abs --print-path tmchow/foo)"
  stderr="$(cat "$tmpdir/stderr")"
  assert_eq "1" "$status" "absolute group path is rejected"
  assert_contains "$stderr" "must be a relative path" "group absolute-path error is explicit"
  teardown
}

test_group_rejects_empty_value() {
  setup
  local status stderr
  status="$(run_ext_with_status --group= --print-path tmchow/foo)"
  stderr="$(cat "$tmpdir/stderr")"
  assert_eq "1" "$status" "empty group value is rejected"
  assert_contains "$stderr" "requires a non-empty value" "empty group error is explicit"
  teardown
}

test_fork_in_oss_mode_defaults_to_upstream_path() {
  setup
  local output
  output="$(run_ext --oss --print-path tmchow/orca)"
  assert_eq "$tmpdir/home/Code/oss/stablyai/orca" "$output" "fork in oss mode defaults to upstream path"
  teardown
}

test_dry_run_does_not_clone() {
  setup
  local output
  output="$(run_ext --dry-run tmchow/orca)"
  assert_eq $'repository: tmchow/orca\ncanonical:  stablyai/orca\ndestination: '"$tmpdir"$'/home/Code/stablyai/orca\ncommand: gh repo clone tmchow/orca '"$tmpdir"$'/home/Code/stablyai/orca' "$output" "dry run describes clone command"
  teardown
}

test_clone_forwards_requested_fork_and_uses_upstream_destination() {
  setup
  local output
  output="$(run_ext tmchow/orca)"
  assert_eq $'clone\ttmchow/orca\t'"$tmpdir"$'/home/Code/stablyai/orca\nCloned tmchow/orca to '"$tmpdir"$'/home/Code/stablyai/orca\nPlaced under upstream project identity: stablyai/orca' "$output" "clone source remains fork while destination is upstream"
  teardown
}

test_clone_flags_are_forwarded() {
  setup
  local output
  output="$(run_ext --upstream-remote-name parent --no-upstream tmchow/orca -- --depth=1)"
  assert_eq $'clone\ttmchow/orca\t'"$tmpdir"$'/home/Code/stablyai/orca\t--upstream-remote-name\tparent\t--no-upstream\t--\t--depth=1\nCloned tmchow/orca to '"$tmpdir"$'/home/Code/stablyai/orca\nPlaced under upstream project identity: stablyai/orca' "$output" "clone flags and git clone flags are forwarded"
  teardown
}

test_url_selector_is_supported_when_gh_resolves_it() {
  setup
  local output
  output="$(run_ext --print-path https://github.com/tmchow/orca)"
  assert_eq "$tmpdir/home/Code/stablyai/orca" "$output" "URL selector works through gh repo view"
  teardown
}

test_url_normalization_handles_pr_issue_tree_and_ssh_urls() {
  setup
  local out_pr out_issue out_tree out_ssh out_ssh_proto out_slash
  out_pr="$(run_ext --oss --print-path https://github.com/stablyai/orca/pull/42)"
  out_issue="$(run_ext --oss --print-path "https://github.com/stablyai/orca/issues/9?tab=1#issuecomment-2")"
  out_tree="$(run_ext --oss --print-path https://github.com/stablyai/orca/tree/main/src/cli)"
  out_ssh="$(run_ext --print-path git@github.com:tmchow/orca.git)"
  out_ssh_proto="$(run_ext --print-path ssh://git@github.com/tmchow/orca.git)"
  out_slash="$(run_ext --print-path tmchow/foo/)"
  assert_eq "$tmpdir/home/Code/oss/stablyai/orca" "$out_pr" "PR URL normalizes to owner/repo"
  assert_eq "$tmpdir/home/Code/oss/stablyai/orca" "$out_issue" "issue URL with query/fragment normalizes"
  assert_eq "$tmpdir/home/Code/oss/stablyai/orca" "$out_tree" "tree URL normalizes to owner/repo"
  assert_eq "$tmpdir/home/Code/stablyai/orca" "$out_ssh" "SCP SSH URL normalizes to owner/repo"
  assert_eq "$tmpdir/home/Code/stablyai/orca" "$out_ssh_proto" "ssh:// URL normalizes to owner/repo"
  assert_eq "$tmpdir/home/Code/tmchow/foo" "$out_slash" "trailing slash normalizes"
  teardown
}

test_enterprise_host_is_preserved() {
  setup
  local dest origin upstream
  dest="$tmpdir/home/Code/oss/acme/widget"
  run_ext --contribute https://ghe.corp.example/acme/widget/pull/7 >/dev/null
  origin="$(git -C "$dest" config --get remote.origin.url)"
  upstream="$(git -C "$dest" config --get remote.upstream.url)"
  assert_eq "https://ghe.corp.example/tmchow/widget.git" "$origin" "enterprise contribute sets enterprise origin"
  assert_eq "https://ghe.corp.example/acme/widget.git" "$upstream" "enterprise contribute sets enterprise upstream"
  teardown
}

test_contribute_print_path_uses_oss_upstream_path_without_mutation() {
  setup
  local output log
  output="$(run_ext --contribute --print-path anthropics/claude-code)"
  log="$(cat "$tmpdir/gh.log")"
  assert_eq "$tmpdir/home/Code/oss/anthropics/claude-code" "$output" "contribute print-path uses upstream oss path"
  assert_not_contains "$log" "repo fork" "contribute print-path does not create fork"
  assert_not_contains "$log" "repo clone" "contribute print-path does not clone"
  teardown
}

test_contribute_dry_run_lists_external_actions_without_mutation() {
  setup
  local output log
  git config --file "$tmpdir/gitconfig" smart-clone.forkOwner tmchow
  git config --file "$tmpdir/gitconfig" smart-clone.gitName "Example User"
  git config --file "$tmpdir/gitconfig" smart-clone.gitEmail user@example.com
  git config --file "$tmpdir/gitconfig" smart-clone.sshAlias github.com-work
  output="$(GIT_CONFIG_GLOBAL="$tmpdir/gitconfig" run_ext --contribute --dry-run anthropics/claude-code)"
  log="$(cat "$tmpdir/gh.log")"
  assert_contains "$output" "mode: contribute" "contribute dry-run names mode"
  assert_contains "$output" "fork-status: missing" "contribute dry-run checks fork state"
  assert_contains "$output" "action: ensure fork tmchow/claude-code from anthropics/claude-code" "contribute dry-run shows fork action"
  assert_contains "$output" "action: clone tmchow/claude-code to $tmpdir/home/Code/oss/anthropics/claude-code" "contribute dry-run shows clone action"
  assert_contains "$output" "origin: git@github.com-work:tmchow/claude-code.git" "contribute dry-run shows ssh alias origin"
  assert_contains "$output" "upstream-push: disabled (no_push)" "contribute dry-run shows upstream push protection"
  assert_contains "$output" "git user.email: user@example.com" "contribute dry-run shows configured identity"
  assert_not_contains "$log" "repo fork" "contribute dry-run does not create fork"
  assert_not_contains "$log" "repo clone" "contribute dry-run does not clone"
  teardown
}

test_contribute_dry_run_reports_existing_fork_and_destination_state() {
  setup
  local dest output log
  dest="$tmpdir/home/Code/oss/anthropics/claude-code"
  mkdir -p "$dest"
  git -C "$dest" init -q
  output="$(GH_FAKE_FORK_EXISTS=1 run_ext --contribute --dry-run anthropics/claude-code)"
  log="$(cat "$tmpdir/gh.log")"
  assert_contains "$output" "fork-status: valid" "dry-run detects existing valid fork"
  assert_contains "$output" "action: reuse existing fork tmchow/claude-code" "dry-run says it will reuse existing fork"
  assert_contains "$output" "destination-status: exists" "dry-run detects existing destination"
  assert_contains "$output" "pass --reconfigure" "dry-run warns that existing destination needs --reconfigure"
  assert_not_contains "$log" "repo fork" "state-aware dry-run does not create fork"
  teardown
}

test_contribute_creates_fork_and_clones_fork_to_upstream_path() {
  setup
  local output dest log origin upstream pushurl gh_resolved upstream_ref
  dest="$tmpdir/home/Code/oss/anthropics/claude-code"
  output="$(run_ext --contribute anthropics/claude-code)"
  log="$(cat "$tmpdir/gh.log")"
  origin="$(git -C "$dest" remote get-url origin)"
  upstream="$(git -C "$dest" remote get-url upstream)"
  pushurl="$(git -C "$dest" config --get remote.upstream.pushurl)"
  gh_resolved="$(git -C "$dest" config --get remote.upstream.gh-resolved)"
  upstream_ref="$(git -C "$dest" rev-parse --verify refs/remotes/upstream/main)"
  assert_contains "$log" "gh repo fork anthropics/claude-code --default-branch-only --clone=false" "contribute creates missing fork"
  assert_contains "$log" "gh repo set-default upstream" "contribute sets gh default repo to upstream"
  assert_contains "$output" $'clone\ttmchow/claude-code\t'"$dest" "contribute clones fork source"
  assert_eq "https://github.com/tmchow/claude-code.git" "$origin" "contribute configures origin to fork"
  assert_eq "https://github.com/anthropics/claude-code.git" "$upstream" "contribute configures upstream remote"
  assert_eq "no_push" "$pushurl" "contribute protects upstream against accidental push"
  assert_eq "base" "$gh_resolved" "contribute marks upstream as gh default base"
  assert_eq "40" "${#upstream_ref}" "contribute fetches upstream refs"
  teardown
}

test_contribute_can_disable_upstream_push_protection() {
  setup
  local dest pushurl
  dest="$tmpdir/home/Code/oss/anthropics/claude-code"
  git config --file "$tmpdir/gitconfig" smart-clone.protectUpstreamPush false
  GIT_CONFIG_GLOBAL="$tmpdir/gitconfig" GH_FAKE_FORK_EXISTS=1 run_ext --contribute anthropics/claude-code >/dev/null
  pushurl="$(git -C "$dest" config --get remote.upstream.pushurl || true)"
  assert_eq "" "$pushurl" "upstream push protection can be opted out via config"
  teardown
}

test_contribute_respects_gh_ssh_protocol() {
  setup
  local dest origin upstream
  dest="$tmpdir/home/Code/oss/anthropics/claude-code"
  GH_FAKE_GIT_PROTOCOL=ssh GH_FAKE_FORK_EXISTS=1 run_ext --contribute anthropics/claude-code >/dev/null
  origin="$(git -C "$dest" config --get remote.origin.url)"
  upstream="$(git -C "$dest" config --get remote.upstream.url)"
  assert_eq "git@github.com:tmchow/claude-code.git" "$origin" "contribute respects ssh git_protocol for origin"
  assert_eq "git@github.com:anthropics/claude-code.git" "$upstream" "contribute respects ssh git_protocol for upstream"
  teardown
}

test_contribute_single_api_user_call() {
  setup
  local count
  GH_FAKE_FORK_EXISTS=1 run_ext --contribute anthropics/claude-code >/dev/null
  count="$(grep -c '^gh api user' "$tmpdir/gh.log")"
  assert_eq "1" "$count" "contribute calls gh api user only once"
  teardown
}

test_contribute_reuses_existing_fork() {
  setup
  local log
  GH_FAKE_FORK_EXISTS=1 run_ext --contribute anthropics/claude-code >/dev/null
  log="$(cat "$tmpdir/gh.log")"
  assert_not_contains "$log" "repo fork anthropics/claude-code" "contribute reuses existing fork without creating"
  assert_contains "$log" "gh repo clone tmchow/claude-code" "contribute clones existing fork"
  teardown
}

test_contribute_sets_identity_and_ssh_alias_when_configured() {
  setup
  local dest origin git_name git_email log
  dest="$tmpdir/home/Code/oss/anthropics/claude-code"
  git config --file "$tmpdir/gitconfig" smart-clone.gitName "Example User"
  git config --file "$tmpdir/gitconfig" smart-clone.gitEmail user@example.com
  git config --file "$tmpdir/gitconfig" smart-clone.sshAlias github.com-work
  GIT_CONFIG_GLOBAL="$tmpdir/gitconfig" run_ext --contribute anthropics/claude-code >/dev/null
  origin="$(git -C "$dest" remote get-url origin)"
  git_name="$(git -C "$dest" config user.name)"
  git_email="$(git -C "$dest" config user.email)"
  log="$(cat "$tmpdir/gh.log")"
  assert_eq "git@github.com-work:tmchow/claude-code.git" "$origin" "contribute clones and sets ssh alias origin"
  assert_not_contains "$log" "gh repo clone" "ssh alias clones directly via git instead of default github.com"
  assert_eq "Example User" "$git_name" "contribute sets configured user.name"
  assert_eq "user@example.com" "$git_email" "contribute sets configured user.email"
  teardown
}

test_contribute_case_insensitive_owner_checks() {
  setup
  local log status stderr
  git config --file "$tmpdir/gitconfig" smart-clone.forkOwner TmChow
  GIT_CONFIG_GLOBAL="$tmpdir/gitconfig" GH_FAKE_LOGIN=tmchow run_ext --contribute anthropics/claude-code >/dev/null
  log="$(cat "$tmpdir/gh.log")"
  assert_not_contains "$log" "--org" "case-differing personal login does not pass --org"

  status="$(run_ext_with_status --contribute --fork-owner Anthropics anthropics/claude-code)"
  stderr="$(cat "$tmpdir/stderr")"
  assert_eq "1" "$status" "same-owner check is case-insensitive"
  assert_contains "$stderr" "upstream owner is the configured fork owner" "case-insensitive same-owner error is explicit"
  teardown
}

test_contribute_custom_fork_name() {
  setup
  local dest log origin
  dest="$tmpdir/home/Code/oss/anthropics/claude-code"
  run_ext --contribute --fork-name my-claude-code anthropics/claude-code >/dev/null
  log="$(cat "$tmpdir/gh.log")"
  origin="$(git -C "$dest" remote get-url origin)"
  assert_contains "$log" "gh repo fork anthropics/claude-code --default-branch-only --clone=false --fork-name my-claude-code" "custom fork-name forwards --fork-name"
  assert_eq "https://github.com/tmchow/my-claude-code.git" "$origin" "custom fork-name sets origin to renamed fork"
  teardown
}

test_contribute_refuses_archived_repo_unless_forced() {
  setup
  local status stderr dest
  dest="$tmpdir/home/Code/oss/anthropics/claude-code"
  status="$(GH_FAKE_ARCHIVED=true run_ext_with_status --contribute anthropics/claude-code)"
  stderr="$(cat "$tmpdir/stderr")"
  assert_eq "1" "$status" "contribute refuses archived repo by default"
  assert_contains "$stderr" "is archived" "archived refusal explains reason"

  GH_FAKE_ARCHIVED=true GH_FAKE_FORK_EXISTS=1 run_ext --contribute --force anthropics/claude-code >/dev/null
  assert_eq "true" "$(git -C "$dest" rev-parse --is-inside-work-tree)" "contribute --force allows archived repo"
  teardown
}

test_normal_mode_hints_on_read_only_repo_and_warns_archived() {
  setup
  local status stderr
  status="$(run_ext_with_status EveryInc/compound-engineering-plugin)"
  stderr="$(cat "$tmpdir/stderr")"
  assert_eq "0" "$status" "normal mode still succeeds on READ repo"
  assert_contains "$stderr" "consider --oss" "normal mode hints about --oss on READ repo"

  status="$(GH_FAKE_ARCHIVED=true run_ext_with_status --oss anthropics/claude-code)"
  stderr="$(cat "$tmpdir/stderr")"
  assert_eq "0" "$status" "oss mode succeeds on archived repo"
  assert_contains "$stderr" "is archived" "oss mode warns on archived repo"
  teardown
}

test_normal_mode_existing_same_repo_is_idempotent() {
  setup
  local dest output status stderr
  dest="$tmpdir/home/Code/tmchow/foo"
  run_ext tmchow/foo >/dev/null
  output="$(run_ext tmchow/foo)"
  assert_contains "$output" "Already cloned tmchow/foo at $dest" "re-running normal clone on matching repo is idempotent"

  # Different remote at same destination must fail safely
  git -C "$dest" remote set-url origin https://github.com/other/bar.git
  status="$(run_ext_with_status tmchow/foo)"
  stderr="$(cat "$tmpdir/stderr")"
  assert_eq "1" "$status" "normal mode refuses to overwrite conflicting remote"
  assert_contains "$stderr" "different remote" "conflicting destination error is explicit"
  teardown
}

test_contribute_no_fork_requires_existing_fork() {
  setup
  local status stderr
  status="$(run_ext_with_status --contribute --no-fork anthropics/claude-code)"
  stderr="$(cat "$tmpdir/stderr")"
  assert_eq "1" "$status" "contribute --no-fork fails when fork is missing"
  assert_contains "$stderr" "required fork does not exist: tmchow/claude-code" "contribute --no-fork explains missing fork"
  teardown
}

test_contribute_existing_destination_requires_reconfigure() {
  setup
  local dest status stderr
  dest="$tmpdir/home/Code/oss/anthropics/claude-code"
  mkdir -p "$dest"
  git -C "$dest" init -q
  git -C "$dest" remote add origin https://github.com/wrong/claude-code.git
  status="$(GH_FAKE_FORK_EXISTS=1 run_ext_with_status --contribute anthropics/claude-code)"
  stderr="$(cat "$tmpdir/stderr")"
  assert_eq "1" "$status" "contribute refuses existing checkout without reconfigure"
  assert_contains "$stderr" "use --contribute --reconfigure" "existing checkout failure points to reconfigure"
  teardown
}

test_contribute_reconfigure_updates_existing_checkout() {
  setup
  local dest output origin upstream git_name git_email pushurl gh_resolved
  dest="$tmpdir/home/Code/oss/anthropics/claude-code"
  mkdir -p "$dest"
  git -C "$dest" init -q
  git -C "$dest" remote add origin https://github.com/wrong/claude-code.git
  git -C "$dest" remote add upstream https://github.com/wrong/upstream.git
  git config --file "$tmpdir/gitconfig" smart-clone.gitName "Example User"
  git config --file "$tmpdir/gitconfig" smart-clone.gitEmail user@example.com
  git config --file "$tmpdir/gitconfig" smart-clone.sshAlias github.com-work
  output="$(GIT_CONFIG_GLOBAL="$tmpdir/gitconfig" GH_FAKE_FORK_EXISTS=1 run_ext --contribute --reconfigure anthropics/claude-code)"
  origin="$(git -C "$dest" remote get-url origin)"
  upstream="$(git -C "$dest" remote get-url upstream)"
  pushurl="$(git -C "$dest" config --get remote.upstream.pushurl)"
  gh_resolved="$(git -C "$dest" config --get remote.upstream.gh-resolved)"
  git_name="$(git -C "$dest" config user.name)"
  git_email="$(git -C "$dest" config user.email)"
  assert_contains "$output" "Reconfigured $dest for contribution to anthropics/claude-code" "reconfigure reports updated checkout"
  assert_eq "git@github.com-work:tmchow/claude-code.git" "$origin" "reconfigure updates origin"
  assert_eq "https://github.com/anthropics/claude-code.git" "$upstream" "reconfigure updates upstream"
  assert_eq "no_push" "$pushurl" "reconfigure protects upstream pushurl"
  assert_eq "base" "$gh_resolved" "reconfigure sets gh default repo"
  assert_eq "Example User" "$git_name" "reconfigure sets user.name"
  assert_eq "user@example.com" "$git_email" "reconfigure sets user.email"
  teardown
}

test_contribute_errors_when_existing_fork_has_wrong_parent() {
  setup
  local status stderr
  status="$(GH_FAKE_BAD_FORK=1 run_ext_with_status --contribute anthropics/claude-code)"
  stderr="$(cat "$tmpdir/stderr")"
  assert_eq "1" "$status" "contribute fails for wrong-parent fork"
  assert_contains "$stderr" "tmchow/claude-code is a fork of other/claude-code, not anthropics/claude-code" "wrong-parent fork error is explicit"
  teardown
}

test_contribute_errors_when_existing_repo_is_not_a_fork() {
  setup
  local status stderr
  status="$(GH_FAKE_NONFORK=1 run_ext_with_status --contribute anthropics/claude-code)"
  stderr="$(cat "$tmpdir/stderr")"
  assert_eq "1" "$status" "contribute fails when fork target is not a fork"
  assert_contains "$stderr" "tmchow/claude-code exists but is not a fork" "non-fork error is explicit"
  teardown
}

test_contribute_org_fork_owner_uses_org_flag() {
  setup
  local log dest origin
  dest="$tmpdir/home/Code/oss/anthropics/claude-code"
  git config --file "$tmpdir/gitconfig" smart-clone.forkOwner octo-org
  GIT_CONFIG_GLOBAL="$tmpdir/gitconfig" GH_FAKE_LOGIN=tmchow run_ext --contribute anthropics/claude-code >/dev/null
  log="$(cat "$tmpdir/gh.log")"
  origin="$(git -C "$dest" remote get-url origin)"
  assert_contains "$log" "gh repo fork anthropics/claude-code --default-branch-only --clone=false --org octo-org" "contribute uses --org for non-login fork owner"
  assert_eq "https://github.com/octo-org/claude-code.git" "$origin" "org fork owner controls origin repo"
  teardown
}

test_contribute_refuses_upstream_owned_by_fork_owner() {
  setup
  local status stderr
  status="$(run_ext_with_status --contribute --fork-owner anthropics anthropics/claude-code)"
  stderr="$(cat "$tmpdir/stderr")"
  assert_eq "1" "$status" "contribute refuses upstream owned by fork owner"
  assert_contains "$stderr" "upstream owner is the configured fork owner" "same-owner contribution error is explicit"
  teardown
}

test_json_output_is_valid_across_modes() {
  setup
  local j_path j_dry j_clone j_contrib_dry j_contrib
  j_path="$(run_ext --print-path --json tmchow/orca)"
  j_dry="$(run_ext --dry-run --json --group illo tmchow/foo)"
  j_clone="$(run_ext --json tmchow/foo 2>/dev/null)"
  j_contrib_dry="$(run_ext --contribute --dry-run --json anthropics/claude-code)"
  j_contrib="$(GH_FAKE_FORK_EXISTS=1 run_ext --contribute --json anthropics/claude-code 2>/dev/null)"

  assert_valid_json "$j_path" "print-path --json produces valid JSON"
  assert_valid_json "$j_dry" "normal dry-run --json produces valid JSON"
  assert_valid_json "$j_clone" "normal clone --json produces valid JSON"
  assert_valid_json "$j_contrib_dry" "contribute dry-run --json produces valid JSON"
  assert_valid_json "$j_contrib" "contribute clone --json produces valid JSON"
  assert_contains "$j_dry" '"group":"illo"' "dry-run JSON includes group"
  assert_contains "$j_clone" '"action":"cloned"' "clone JSON reports cloned action"
  assert_contains "$j_contrib" '"upstreamPushProtected":true' "contribute JSON reports upstream push protection"
  teardown
}

test_path_file_records_destination() {
  setup
  local path_file recorded
  path_file="$tmpdir/path.out"
  GH_SMART_CLONE_PATH_FILE="$path_file" run_ext --group illo tmchow/foo >/dev/null
  recorded="$(cat "$path_file")"
  assert_eq "$tmpdir/home/Code/tmchow/illo/foo" "$recorded" "clone writes resolved destination to GH_SMART_CLONE_PATH_FILE"

  : >"$path_file"
  GH_SMART_CLONE_PATH_FILE="$path_file" run_ext locate tmchow/foo >/dev/null
  recorded="$(cat "$path_file")"
  assert_eq "$tmpdir/home/Code/tmchow/illo/foo" "$recorded" "locate writes matched destination to GH_SMART_CLONE_PATH_FILE"
  teardown
}

test_list_reports_first_party_oss_contribute_and_grouped_repos() {
  setup
  run_ext --group illo tmchow/foo >/dev/null
  run_ext --oss stablyai/orca >/dev/null
  GH_FAKE_FORK_EXISTS=1 run_ext --contribute anthropics/claude-code >/dev/null

  local all_out oss_out fp_out json_out
  all_out="$(run_ext list)"
  oss_out="$(run_ext list --oss)"
  fp_out="$(run_ext list --first-party)"
  json_out="$(run_ext list --json)"

  assert_contains "$all_out" "first-party" "list identifies first-party repo"
  assert_contains "$all_out" "[group:illo]" "list annotates grouped repo"
  assert_contains "$all_out" "oss" "list identifies oss repo"
  assert_contains "$all_out" "contribute" "list identifies contribute repo"
  assert_not_contains "$oss_out" "tmchow/illo/foo" "list --oss excludes first-party repos"
  assert_not_contains "$fp_out" "anthropics/claude-code" "list --first-party excludes oss repos"
  assert_valid_json "$json_out" "list --json emits valid JSON"
  assert_contains "$json_out" '"group":"illo"' "list --json includes group metadata"
  teardown
}

test_locate_finds_grouped_and_oss_checkouts_by_slug_or_url() {
  setup
  run_ext --group illo tmchow/foo >/dev/null
  GH_FAKE_FORK_EXISTS=1 run_ext --contribute anthropics/claude-code >/dev/null

  local found_grouped found_pr found_fork json_found status
  found_grouped="$(run_ext locate tmchow/foo)"
  found_pr="$(run_ext locate https://github.com/anthropics/claude-code/pull/99)"
  found_fork="$(run_ext locate tmchow/claude-code)"
  json_found="$(run_ext locate --json anthropics/claude-code)"
  status="$(run_ext_with_status locate nobody/missing)"

  assert_eq "$tmpdir/home/Code/tmchow/illo/foo" "$found_grouped" "locate finds repo inside group folder"
  assert_eq "$tmpdir/home/Code/oss/anthropics/claude-code" "$found_pr" "locate normalizes PR URL and finds oss checkout"
  assert_eq "$tmpdir/home/Code/oss/anthropics/claude-code" "$found_fork" "locate matches by fork origin slug"
  assert_valid_json "$json_found" "locate --json emits valid JSON"
  assert_eq "1" "$status" "locate exits 1 when no checkout matches"
  teardown
}

test_doctor_passes_on_healthy_workspace() {
  setup
  run_ext --group illo tmchow/foo >/dev/null
  run_ext --oss stablyai/orca >/dev/null
  GH_FAKE_FORK_EXISTS=1 run_ext --contribute anthropics/claude-code >/dev/null

  local status stdout json_out
  status="$(run_ext_with_status doctor)"
  stdout="$(cat "$tmpdir/stdout")"
  json_out="$(run_ext doctor --json)"

  assert_eq "0" "$status" "doctor exits 0 on healthy workspace"
  assert_contains "$stdout" "3 healthy, 0 issue(s)" "doctor reports all repos healthy"
  assert_valid_json "$json_out" "doctor --json emits valid JSON"
  assert_contains "$json_out" '"issues":0' "doctor --json reports zero issues"
  teardown
}

test_doctor_detects_drift_and_suggests_fixes() {
  setup
  # 1. Misplaced fork under fork owner + unprotected upstream + missing gh-resolved
  local bad_fork="$tmpdir/home/Code/oss/tmchow/claude-code"
  mkdir -p "$bad_fork"
  git -C "$bad_fork" init -q
  git -C "$bad_fork" remote add origin https://github.com/tmchow/claude-code.git
  git -C "$bad_fork" remote add upstream https://github.com/anthropics/claude-code.git
  git -C "$bad_fork" config smart-clone.mode contribute

  # 2. Missing origin repo
  local no_origin="$tmpdir/home/Code/tmchow/orphan"
  mkdir -p "$no_origin"
  git -C "$no_origin" init -q

  # Configure sshAlias & identity so contribution checkout drift is also detected
  git config --file "$tmpdir/gitconfig" smart-clone.sshAlias github.com-work
  git config --file "$tmpdir/gitconfig" smart-clone.gitEmail user@example.com

  local status stdout json_status json_out
  status="$(GIT_CONFIG_GLOBAL="$tmpdir/gitconfig" run_ext_with_status doctor)"
  stdout="$(cat "$tmpdir/stdout")"
  json_status="$(GIT_CONFIG_GLOBAL="$tmpdir/gitconfig" run_ext_with_status doctor --json)"
  json_out="$(cat "$tmpdir/stdout")"

  assert_eq "1" "$status" "doctor exits 1 when issues are found"
  assert_contains "$stdout" "[fork-path-mismatch]" "doctor detects fork placed under fork owner"
  assert_contains "$stdout" "[upstream-push-unprotected]" "doctor detects unprotected upstream pushurl"
  assert_contains "$stdout" "[gh-default-not-upstream]" "doctor detects missing gh default upstream"
  assert_contains "$stdout" "[ssh-alias-mismatch]" "doctor detects sshAlias drift"
  assert_contains "$stdout" "[identity-mismatch]" "doctor detects git identity drift"
  assert_contains "$stdout" "[missing-origin]" "doctor detects missing origin"
  assert_eq "1" "$json_status" "doctor --json exits 1 when issues are found"
  assert_valid_json "$json_out" "doctor --json with findings emits valid JSON"
  teardown
}

test_doctor_single_path_mode() {
  setup
  GH_FAKE_FORK_EXISTS=1 run_ext --contribute anthropics/claude-code >/dev/null
  local target="$tmpdir/home/Code/oss/anthropics/claude-code"
  local status stdout
  status="$(run_ext_with_status doctor "$target")"
  stdout="$(cat "$tmpdir/stdout")"
  assert_eq "0" "$status" "doctor on single healthy path exits 0"
  assert_contains "$stdout" "Checked 1 repository(ies): 1 healthy, 0 issue(s)" "doctor single path audits only that repo"
  teardown
}

test_ssh_alias_clone_forwards_git_flags_before_url() {
  setup
  local dest
  dest="$tmpdir/home/Code/oss/anthropics/claude-code"
  git config --file "$tmpdir/gitconfig" smart-clone.sshAlias github.com-work
  GIT_CONFIG_GLOBAL="$tmpdir/gitconfig" GH_FAKE_FORK_EXISTS=1 run_ext --contribute anthropics/claude-code -- --depth=1 >/dev/null
  assert_eq "true" "$(git -C "$dest" rev-parse --is-inside-work-tree)" "sshAlias clone succeeds when git clone flags like --depth=1 are passed"
  teardown
}

test_https_url_with_port_strips_port_from_host() {
  setup
  local out
  out="$(run_ext --print-path https://ghe.corp.example:8443/acme/widget/pull/5)"
  assert_eq "$tmpdir/home/Code/acme/widget" "$out" "HTTPS URL with port strips port before gh repo view"
  teardown
}

test_different_hosts_do_not_collide_in_clone_or_locate() {
  setup
  # Clone enterprise repo into oss/acme/widget
  run_ext --oss https://ghe.corp.example/acme/widget >/dev/null

  # Requesting github.com/acme/widget into same destination must fail, not claim Already cloned
  local status stderr loc_gh loc_ghe
  status="$(run_ext_with_status --oss acme/widget)"
  stderr="$(cat "$tmpdir/stderr")"
  assert_eq "1" "$status" "existing GHE checkout does not satisfy github.com clone request"
  assert_contains "$stderr" "different remote" "host mismatch refusal is explicit"

  # locate must distinguish hosts
  loc_gh="$(run_ext_with_status locate acme/widget)"
  loc_ghe="$(run_ext locate ghe.corp.example/acme/widget)"
  assert_eq "1" "$loc_gh" "locate acme/widget (github.com) does not match GHE checkout"
  assert_eq "$tmpdir/home/Code/oss/acme/widget" "$loc_ghe" "locate with GHE host finds GHE checkout"
  teardown
}

test_existing_parent_checkout_refuses_fork_clone_request() {
  setup
  run_ext stablyai/orca >/dev/null
  local status stderr
  status="$(run_ext_with_status tmchow/orca)"
  stderr="$(cat "$tmpdir/stderr")"
  assert_eq "1" "$status" "existing parent checkout refuses fork clone request instead of noop"
  assert_contains "$stderr" "different remote" "parent-vs-fork mismatch error is explicit"
  teardown
}

test_reconfigure_clears_no_push_when_protection_opted_out() {
  setup
  local dest json_out pushurl
  dest="$tmpdir/home/Code/oss/anthropics/claude-code"
  GH_FAKE_FORK_EXISTS=1 run_ext --contribute anthropics/claude-code >/dev/null
  assert_eq "no_push" "$(git -C "$dest" config --get remote.upstream.pushurl)" "initial contribute sets no_push"

  git config --file "$tmpdir/gitconfig" smart-clone.protectUpstreamPush false
  json_out="$(GIT_CONFIG_GLOBAL="$tmpdir/gitconfig" GH_FAKE_FORK_EXISTS=1 run_ext --contribute --reconfigure --json anthropics/claude-code 2>/dev/null)"
  pushurl="$(git -C "$dest" config --get remote.upstream.pushurl || true)"
  assert_eq "" "$pushurl" "reconfigure with protectUpstreamPush=false clears existing no_push"
  assert_contains "$json_out" '"upstreamPushProtected":false' "JSON reports actual unprotected state"
  teardown
}

test_scan_finds_hidden_and_deeply_nested_checkouts() {
  setup
  run_ext tmchow/.github >/dev/null
  run_ext --group .work/a/b/c/d/e/f tmchow/foo >/dev/null

  local list_out loc_hidden loc_deep
  list_out="$(run_ext list)"
  loc_hidden="$(run_ext locate tmchow/.github)"
  loc_deep="$(run_ext locate tmchow/foo)"
  assert_contains "$list_out" "tmchow/.github" "list discovers hidden .github repo"
  assert_contains "$list_out" "[group:.work/a/b/c/d/e/f]" "list discovers hidden and deeply nested groups"
  assert_eq "$tmpdir/home/Code/tmchow/.github" "$loc_hidden" "locate finds hidden .github checkout"
  assert_eq "$tmpdir/home/Code/tmchow/.work/a/b/c/d/e/f/foo" "$loc_deep" "locate finds deeply nested hidden-group checkout"
  teardown
}

test_doctor_handles_relative_roots_spaces_and_preserves_settings() {
  setup
  local ws_root="$tmpdir/Code Work"
  local custom_oss="$ws_root/oss"
  local dest="$custom_oss/acme/client work/widget"
  mkdir -p "$dest"
  git -C "$dest" init -q
  git -C "$dest" remote add origin https://ghe.corp.example/octo-org/my-widget.git
  git -C "$dest" remote add upstream https://ghe.corp.example/acme/widget.git
  git -C "$dest" remote set-url --push upstream no_push
  git -C "$dest" config remote.upstream.gh-resolved base
  git -C "$dest" config smart-clone.mode contribute
  git -C "$dest" config smart-clone.host ghe.corp.example

  git config --file "$tmpdir/gitconfig" smart-clone.gitEmail user@example.com

  local status stdout
  status="$(cd "$tmpdir" && GIT_CONFIG_GLOBAL="$tmpdir/gitconfig" run_ext_with_status doctor --prefix "./Code Work" "./Code Work/oss/acme/client work/widget")"
  stdout="$(cat "$tmpdir/stdout")"
  assert_eq "1" "$status" "doctor with relative --prefix detects drift in single-path mode"
  assert_contains "$stdout" "[identity-mismatch]" "relative root resolves cleanly to detect contribution identity drift"
  assert_contains "$stdout" "--oss-prefix" "repair command preserves custom --oss-prefix"
  assert_contains "$stdout" "--group client\\ work" "repair command shell-quotes group with spaces"
  assert_contains "$stdout" "--fork-owner octo-org" "repair command preserves fork owner"
  assert_contains "$stdout" "--fork-name my-widget" "repair command preserves custom fork name"
  assert_contains "$stdout" "ghe.corp.example/acme/widget" "repair command preserves Enterprise host"
  teardown
}

test_oss_inspection_fork_is_not_treated_as_contribute() {
  setup
  local dest="$tmpdir/home/Code/oss/stablyai/orca"
  run_ext --oss tmchow/orca >/dev/null
  # Simulate gh repo clone adding upstream remote for an --oss fork inspection
  git -C "$dest" remote add upstream https://github.com/stablyai/orca.git
  git -C "$dest" config remote.upstream.gh-resolved base

  git config --file "$tmpdir/gitconfig" smart-clone.gitEmail user@example.com
  git config --file "$tmpdir/gitconfig" smart-clone.sshAlias github.com-work

  local list_out status
  list_out="$(GIT_CONFIG_GLOBAL="$tmpdir/gitconfig" run_ext list --oss)"
  status="$(GIT_CONFIG_GLOBAL="$tmpdir/gitconfig" run_ext_with_status doctor "$dest")"
  assert_contains "$list_out" "oss " "oss inspection clone of fork stays labeled oss"
  assert_not_contains "$list_out" "contribute" "oss inspection clone of fork is not mislabeled contribute"
  assert_eq "0" "$status" "doctor does not demand contribution identity on --oss inspection fork"
  teardown
}

test_symlinked_oss_root_is_not_scanned_twice() {
  setup
  mkdir -p "$tmpdir/home/Code" "$tmpdir/external-oss"
  ln -s "$tmpdir/external-oss" "$tmpdir/home/Code/oss"

  run_ext tmchow/foo >/dev/null
  run_ext --oss stablyai/orca >/dev/null

  local list_out count_orca
  list_out="$(run_ext list)"
  count_orca="$(printf '%s\n' "$list_out" | grep -c 'stablyai/orca')"
  assert_eq "1" "$count_orca" "symlinked oss root is not scanned twice by list"
  assert_not_contains "$list_out" "first-party  stablyai/orca" "symlinked oss repo is not misclassified as first-party"
  teardown
}

test_locate_finds_ssh_alias_url_and_no_upstream_fork() {
  setup
  # 1. Fork cloned with --no-upstream (no upstream remote, placed at stablyai/orca)
  run_ext --no-upstream tmchow/orca >/dev/null
  local loc_upstream
  loc_upstream="$(run_ext locate stablyai/orca)"
  assert_eq "$tmpdir/home/Code/stablyai/orca" "$loc_upstream" "locate finds fork by upstream slug even when cloned with --no-upstream"

  # 2. SSH alias URL pasted directly into locate
  git config --file "$tmpdir/gitconfig" smart-clone.sshAlias github.com-work
  GIT_CONFIG_GLOBAL="$tmpdir/gitconfig" GH_FAKE_FORK_EXISTS=1 run_ext --contribute anthropics/claude-code >/dev/null
  local loc_ssh
  loc_ssh="$(GIT_CONFIG_GLOBAL="$tmpdir/gitconfig" run_ext locate git@github.com-work:tmchow/claude-code.git)"
  assert_eq "$tmpdir/home/Code/oss/anthropics/claude-code" "$loc_ssh" "locate matches pasted SSH alias URL"
  teardown
}

test_doctor_move_repair_handles_occupied_dest_and_legacy_oss_mode() {
  setup
  # Occupied destination must not suggest bare mv into existing checkout
  local canonical="$tmpdir/home/Code/oss/anthropics/claude-code"
  local misplaced="$tmpdir/home/Code/oss/tmchow/claude-code"
  mkdir -p "$canonical" "$misplaced"
  git -C "$canonical" init -q
  git -C "$canonical" remote add origin https://github.com/anthropics/claude-code.git
  git -C "$canonical" config smart-clone.mode oss

  git -C "$misplaced" init -q
  git -C "$misplaced" remote add origin https://github.com/tmchow/claude-code.git
  git -C "$misplaced" remote add upstream https://github.com/anthropics/claude-code.git
  git -C "$misplaced" config remote.upstream.gh-resolved base
  # Intentionally omit smart-clone.mode to simulate a pre-v0.5 oss/ checkout with upstream

  local status stdout
  status="$(run_ext_with_status doctor "$misplaced")"
  stdout="$(cat "$tmpdir/stdout")"
  assert_eq "1" "$status" "doctor flags misplaced legacy oss checkout"
  assert_contains "$stdout" "already exists; reconcile checkouts" "doctor refuses mv into occupied canonical destination"
  assert_not_contains "$stdout" "mv " "occupied destination repair does not suggest mv"
  assert_contains "$stdout" "[untracked-oss-mode]" "doctor flags pre-v0.5 oss checkout with upstream and no smart-clone.mode"

  # When destination is free, repair includes mkdir -p before mv
  rm -rf "$canonical"
  status="$(run_ext_with_status doctor "$misplaced")"
  stdout="$(cat "$tmpdir/stdout")"
  assert_contains "$stdout" "mkdir -p " "free destination move repair creates missing parent folders"
  teardown
}

test_repointed_origin_is_not_masked_by_saved_canonical() {
  setup
  # 1. Repointing origin on a normal checkout must be detected by doctor and locate
  run_ext tmchow/foo >/dev/null
  local normal_dest="$tmpdir/home/Code/tmchow/foo"
  git -C "$normal_dest" remote set-url origin https://github.com/other/project.git

  local doc_status doc_out loc_old
  doc_status="$(run_ext_with_status doctor "$normal_dest")"
  doc_out="$(cat "$tmpdir/stdout")"
  loc_old="$(run_ext_with_status locate tmchow/foo)"
  assert_eq "1" "$doc_status" "doctor flags path-mismatch after normal checkout origin is repointed"
  assert_contains "$doc_out" "[path-mismatch]" "repointed normal checkout emits path-mismatch"
  assert_eq "1" "$loc_old" "locate does not return repointed normal checkout for old slug"

  # 2. Repointing origin on a --no-upstream fork invalidates saved smart-clone.canonical
  run_ext --no-upstream tmchow/orca >/dev/null
  local fork_dest="$tmpdir/home/Code/stablyai/orca"
  git -C "$fork_dest" remote set-url origin https://github.com/other/different.git

  doc_status="$(run_ext_with_status doctor "$fork_dest")"
  doc_out="$(cat "$tmpdir/stdout")"
  loc_old="$(run_ext_with_status locate stablyai/orca)"
  assert_eq "1" "$doc_status" "doctor flags path-mismatch when --no-upstream fork origin is repointed"
  assert_contains "$doc_out" "[path-mismatch]" "repointed fork emits path-mismatch despite stale smart-clone.canonical"
  assert_eq "1" "$loc_old" "locate ignores stale smart-clone.canonical after origin change"
  teardown
}

test_url_normalization_owner_equals_repo_and_at_in_path() {
  setup
  local out_profile out_scoped
  out_profile="$(run_ext --print-path https://github.com/alice/alice)"
  out_scoped="$(run_ext --oss --print-path https://github.com/acme/widget/blob/main/src/@scope/file.ts)"
  assert_eq "$tmpdir/home/Code/alice/alice" "$out_profile" "owner==repo profile repo URL normalizes cleanly"
  assert_eq "$tmpdir/home/Code/oss/acme/widget" "$out_scoped" "@ in URL path does not corrupt parsed host or slug"
  teardown
}

test_explicit_github_url_overrides_enterprise_gh_host() {
  setup
  local log
  GH_HOST=ghe.corp.example run_ext --print-path https://github.com/acme/widget >/dev/null
  log="$(cat "$tmpdir/gh.log")"
  assert_contains "$log" "[GH_HOST=github.com]" "explicit github.com URL pins GH_HOST to github.com"
  teardown
}

test_contribute_fork_input_checks_parent_archive_status() {
  setup
  local status stderr
  status="$(GH_FAKE_ARCHIVED=true GH_FAKE_FORK_ARCHIVED=false run_ext_with_status --contribute tmchow/orca)"
  stderr="$(cat "$tmpdir/stderr")"
  assert_eq "1" "$status" "contribute on active fork of archived parent refuses without --force"
  assert_contains "$stderr" "stablyai/orca is archived" "archived error names the upstream parent"
  teardown
}

test_multi_pushurl_protection_optout_and_audit() {
  setup
  local dest pushurls doc_status doc_out
  dest="$tmpdir/home/Code/oss/anthropics/claude-code"
  GH_FAKE_FORK_EXISTS=1 run_ext --contribute anthropics/claude-code >/dev/null

  # Add a real push URL BEFORE no_push so --get would see no_push but git would still push
  git -C "$dest" config --unset-all remote.upstream.pushurl
  git -C "$dest" config --add remote.upstream.pushurl https://github.com/anthropics/claude-code.git
  git -C "$dest" config --add remote.upstream.pushurl no_push

  doc_status="$(run_ext_with_status doctor "$dest")"
  doc_out="$(cat "$tmpdir/stdout")"
  assert_eq "1" "$doc_status" "doctor detects unprotected upstream when another pushurl precedes no_push"
  assert_contains "$doc_out" "[upstream-push-unprotected]" "doctor reports upstream-push-unprotected for multi-pushurl"
  assert_contains "$doc_out" "--replace-all remote.upstream.pushurl no_push" "doctor suggests replace-all fix"

  # Opting out removes ONLY no_push and preserves the custom pushurl
  git config --file "$tmpdir/gitconfig" smart-clone.protectUpstreamPush false
  GIT_CONFIG_GLOBAL="$tmpdir/gitconfig" GH_FAKE_FORK_EXISTS=1 run_ext --contribute --reconfigure anthropics/claude-code >/dev/null
  pushurls="$(git -C "$dest" config --get-all remote.upstream.pushurl)"
  assert_eq "https://github.com/anthropics/claude-code.git" "$pushurls" "opt-out removes only no_push and preserves custom pushurl"

  # Re-enabling protection replaces all pushurls cleanly without failing
  git -C "$dest" config --add remote.upstream.pushurl https://example.com/mirror.git
  GH_FAKE_FORK_EXISTS=1 run_ext --contribute --reconfigure anthropics/claude-code >/dev/null
  pushurls="$(git -C "$dest" config --get-all remote.upstream.pushurl)"
  assert_eq "no_push" "$pushurls" "reconfigure with protection replaces all upstream pushurls with single no_push"
  teardown
}

test_nested_subdir_inside_ancestor_repo_is_not_treated_as_checkout() {
  setup
  # Create an ancestor git repo at ~/Code/tmchow with matching origin
  mkdir -p "$tmpdir/home/Code/tmchow/foo"
  git -C "$tmpdir/home/Code/tmchow" init -q
  git -C "$tmpdir/home/Code/tmchow" remote add origin https://github.com/tmchow/foo.git

  local status stderr
  status="$(run_ext_with_status tmchow/foo)"
  stderr="$(cat "$tmpdir/stderr")"
  assert_eq "1" "$status" "nested subdir inside ancestor git repo is rejected as not a git repo root"
  assert_contains "$stderr" "not a git repository" "nested subdir failure is explicit"
  teardown
}

test_locate_does_not_write_path_file_on_ambiguous_multi_match() {
  setup
  run_ext stablyai/orca >/dev/null
  run_ext --oss stablyai/orca >/dev/null

  local path_file="$tmpdir/path.out"
  : >"$path_file"
  GH_SMART_CLONE_PATH_FILE="$path_file" run_ext locate stablyai/orca >/dev/null
  assert_eq "" "$(cat "$path_file")" "locate leaves path file empty when multiple checkouts match"
  teardown
}

test_doctor_flags_missing_upstream_on_contribute_and_json_includes_fetch_warning() {
  setup
  local dest="$tmpdir/home/Code/oss/anthropics/claude-code"
  GH_FAKE_FORK_EXISTS=1 run_ext --contribute anthropics/claude-code >/dev/null

  # Remove upstream remote on recorded contribute checkout
  git -C "$dest" remote remove upstream
  local doc_status doc_out
  doc_status="$(run_ext_with_status doctor "$dest")"
  doc_out="$(cat "$tmpdir/stdout")"
  assert_eq "1" "$doc_status" "doctor fails when contribute checkout loses upstream remote"
  assert_contains "$doc_out" "[missing-upstream]" "doctor flags missing-upstream explicitly"
  assert_not_contains "$doc_out" "[path-mismatch]" "doctor does not suggest moving checkout to fork owner when upstream is missing"

  # Failed upstream fetch is surfaced in --json warnings
  local json_out
  json_out="$(GH_FAKE_FORK_EXISTS=1 run_ext --contribute --reconfigure --json --prefix "$tmpdir/home/Code" anthropics/claude-code 2>/dev/null || true)"
  assert_valid_json "$json_out" "reconfigure --json stays valid JSON"

  # Simulate unreachable upstream by overriding remotes redirect to an empty dir
  local empty_remotes="$tmpdir/empty-remotes"
  mkdir -p "$empty_remotes"
  json_out="$(PATH="$tmpdir/bin:$PATH" HOME="$tmpdir/home" GH_FAKE_LOG="$tmpdir/gh.log" GH_FAKE_STATE="$tmpdir/state" GH_FAKE_FORK_EXISTS=1 \
    GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0="url.$empty_remotes/.insteadOf" GIT_CONFIG_VALUE_0="https://github.com/" \
    "$EXT" --contribute --reconfigure --json anthropics/claude-code 2>/dev/null)"
  assert_valid_json "$json_out" "json output with fetch warning is valid JSON"
  assert_contains "$json_out" "could not fetch upstream" "json warnings include failed upstream fetch"
  teardown
}

test_scan_skips_directory_symlink_cycles_and_init_uses_command_gh() {
  setup
  run_ext tmchow/foo >/dev/null
  ln -s "$tmpdir/home/Code" "$tmpdir/home/Code/tmchow/loop-link"

  local list_out count_foo bash_init zsh_init fish_init
  list_out="$(run_ext list)"
  count_foo="$(printf '%s\n' "$list_out" | grep -c 'tmchow/foo')"
  assert_eq "1" "$count_foo" "scanner skips directory symlinks without looping or duplicating repos"

  bash_init="$(run_ext init --cmd gh bash)"
  zsh_init="$(run_ext init --cmd gh zsh)"
  fish_init="$(run_ext init --cmd gh fish)"
  assert_contains "$bash_init" "command gh smart-clone" "bash init wrapper uses command gh to avoid recursion"
  assert_contains "$zsh_init" "command gh smart-clone" "zsh init wrapper uses command gh to avoid recursion"
  assert_contains "$fish_init" "command env GH_SMART_CLONE_PATH_FILE=" "fish init wrapper uses command env so gh executes externally without calling env command"
  teardown
}

test_init_emits_valid_shell_wrappers() {
  setup
  local bash_out zsh_out fish_out custom_out status
  bash_out="$(run_ext init bash)"
  zsh_out="$(run_ext init zsh)"
  fish_out="$(run_ext init fish)"
  custom_out="$(run_ext init --cmd smartcd bash)"
  status="$(run_ext_with_status init tcsh)"

  assert_contains "$bash_out" "gsc()" "init bash emits gsc function"
  assert_contains "$zsh_out" "compdef _gsc_complete gsc" "init zsh emits zsh completion"
  assert_contains "$fish_out" "function gsc" "init fish emits fish function"
  assert_contains "$custom_out" "smartcd()" "init --cmd customizes function name"
  assert_eq "1" "$status" "init rejects unsupported shell"

  if printf '%s\n' "$bash_out" | /bin/bash -n 2>/dev/null; then
    printf 'ok - init bash output passes bash -n syntax check\n'
  else
    printf 'not ok - init bash output passes bash -n syntax check\n'
    failures=$((failures + 1))
  fi
  teardown
}

tests=(
  test_skill_frontmatter_is_agent_trigger_ready
  test_normal_repo_uses_owner_path
  test_org_repo_uses_org_path
  test_fork_defaults_to_upstream_path
  test_fork_can_use_fork_path
  test_prefix_flag_changes_root
  test_prefix_env_changes_root
  test_git_config_prefix_changes_root
  test_oss_mode_uses_prefix_oss_root
  test_external_alias_uses_oss_root
  test_oss_mode_respects_normal_prefix
  test_oss_prefix_flag_overrides_oss_root_and_implies_oss_mode
  test_oss_prefix_env_overrides_git_config
  test_oss_prefix_git_config_overrides_default
  test_oss_prefix_flag_overrides_env_and_config
  test_fork_in_oss_mode_defaults_to_upstream_path
  test_group_inserts_segment_between_owner_and_repo
  test_group_short_flag_works
  test_group_composes_with_oss_mode
  test_group_composes_with_contribute_path
  test_group_allows_nested_segments
  test_group_dry_run_reports_group
  test_group_contribute_dry_run_reports_group
  test_group_rejects_parent_traversal
  test_group_rejects_absolute_path
  test_group_rejects_empty_value
  test_dry_run_does_not_clone
  test_clone_forwards_requested_fork_and_uses_upstream_destination
  test_clone_flags_are_forwarded
  test_url_selector_is_supported_when_gh_resolves_it
  test_url_normalization_handles_pr_issue_tree_and_ssh_urls
  test_enterprise_host_is_preserved
  test_contribute_print_path_uses_oss_upstream_path_without_mutation
  test_contribute_dry_run_lists_external_actions_without_mutation
  test_contribute_dry_run_reports_existing_fork_and_destination_state
  test_contribute_creates_fork_and_clones_fork_to_upstream_path
  test_contribute_can_disable_upstream_push_protection
  test_contribute_respects_gh_ssh_protocol
  test_contribute_single_api_user_call
  test_contribute_reuses_existing_fork
  test_contribute_sets_identity_and_ssh_alias_when_configured
  test_contribute_case_insensitive_owner_checks
  test_contribute_custom_fork_name
  test_contribute_refuses_archived_repo_unless_forced
  test_normal_mode_hints_on_read_only_repo_and_warns_archived
  test_normal_mode_existing_same_repo_is_idempotent
  test_contribute_no_fork_requires_existing_fork
  test_contribute_existing_destination_requires_reconfigure
  test_contribute_reconfigure_updates_existing_checkout
  test_contribute_errors_when_existing_fork_has_wrong_parent
  test_contribute_errors_when_existing_repo_is_not_a_fork
  test_contribute_org_fork_owner_uses_org_flag
  test_contribute_refuses_upstream_owned_by_fork_owner
  test_json_output_is_valid_across_modes
  test_path_file_records_destination
  test_list_reports_first_party_oss_contribute_and_grouped_repos
  test_locate_finds_grouped_and_oss_checkouts_by_slug_or_url
  test_doctor_passes_on_healthy_workspace
  test_doctor_detects_drift_and_suggests_fixes
  test_doctor_single_path_mode
  test_ssh_alias_clone_forwards_git_flags_before_url
  test_https_url_with_port_strips_port_from_host
  test_different_hosts_do_not_collide_in_clone_or_locate
  test_existing_parent_checkout_refuses_fork_clone_request
  test_reconfigure_clears_no_push_when_protection_opted_out
  test_scan_finds_hidden_and_deeply_nested_checkouts
  test_doctor_handles_relative_roots_spaces_and_preserves_settings
  test_oss_inspection_fork_is_not_treated_as_contribute
  test_symlinked_oss_root_is_not_scanned_twice
  test_locate_finds_ssh_alias_url_and_no_upstream_fork
  test_doctor_move_repair_handles_occupied_dest_and_legacy_oss_mode
  test_repointed_origin_is_not_masked_by_saved_canonical
  test_url_normalization_owner_equals_repo_and_at_in_path
  test_explicit_github_url_overrides_enterprise_gh_host
  test_contribute_fork_input_checks_parent_archive_status
  test_multi_pushurl_protection_optout_and_audit
  test_nested_subdir_inside_ancestor_repo_is_not_treated_as_checkout
  test_locate_does_not_write_path_file_on_ambiguous_multi_match
  test_doctor_flags_missing_upstream_on_contribute_and_json_includes_fetch_warning
  test_scan_skips_directory_symlink_cycles_and_init_uses_command_gh
  test_init_emits_valid_shell_wrappers
)

for test_name in "${tests[@]}"; do
  "$test_name"
done

if ((failures)); then
  printf '%d test(s) failed\n' "$failures" >&2
  exit 1
fi

printf '%d test(s) passed\n' "${#tests[@]}"
