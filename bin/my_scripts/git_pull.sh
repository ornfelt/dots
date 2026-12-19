#!/usr/bin/env bash

RESET='\033[0m'
RED='\033[31m'
GREEN='\033[32m'
BLUE='\033[34m'
YELLOW='\033[33m'

error() { printf "%b%s%b\n" "$RED" "$1" "$RESET"; }

function Usage() {
  cat <<EOF
Usage: $(basename "$0") [anything]
       $(basename "$0") help | --help | -h

Pull the current branch from GitHub using a token from the environment
(GITHUB_TOKEN, or ALT_GITHUB_TOKEN for archornf repos). The token is never on
a command line: a one-off git credential helper reads it from the environment.

Arguments:
  (none)            Run the git pull.
  anything else     Print the git pull command instead of running it.
  -h, --help, help  Show this help.
EOF
}

# ${1,,}: lowercase, so HELP / --Help / -H also work
case "${1,,}" in
  help|--help|-h)
    Usage
    exit 0
    ;;
esac

OutputOnly=""
#if [[ "$1" == "--output-only" ]]; then
if [[ $# -gt 0 ]]; then
  OutputOnly="true"
fi

currentBranch="$(git rev-parse --abbrev-ref HEAD 2>/dev/null)"
pushUrl="$(git remote get-url --push origin 2>/dev/null)"

if [[ -z "$currentBranch" || -z "$pushUrl" ]]; then
  error "Unable to determine current branch or remote URL."
  exit 1
fi

if [[ "$pushUrl" =~ github\.com[:/]([^/]+)/([^/]+)(\.git)?$ ]]; then
  repoOwner="${BASH_REMATCH[1]}"
  repoName="${BASH_REMATCH[2]}"
else
  error "Could not extract owner/organization from remote URL."
  exit 1
fi

case "$repoOwner" in
  ornfelt|sveawebpay|rewow)
    tokenEnvVarName="GITHUB_TOKEN"
    ;;
  archornf)
    tokenEnvVarName="ALT_GITHUB_TOKEN"
    ;;
  *)
    error "Unsupported repository owner: $repoOwner"
    exit 1
    ;;
esac

if [[ "$repoName" == "my_notes" ]]; then
    tokenEnvVarName="GITHUB_TOKEN"
fi

tokenValue="${!tokenEnvVarName}"

if [[ -z "$tokenValue" ]]; then
  error "No token found for repository owner: $repoOwner"
  exit 1
fi

# Pulling from a URL instead of from origin doesn't update origin/<branch>, so
# git would say the branch is ahead by the pulled commits. Point it at what was
# fetched (FETCH_HEAD) after a successful pull, like pulling from origin does.
syncCommand="git update-ref refs/remotes/origin/${currentBranch} FETCH_HEAD"
# A URL pull never sets an upstream either, and without one git status doesn't
# compare the branch with origin at all. Set it once origin/<branch> exists.
if ! git rev-parse -q --verify '@{u}' >/dev/null 2>&1; then
  syncCommand+=" && git branch --set-upstream-to=origin/${currentBranch}"
fi

# The token stays off the command line, as in git_push.sh: git asks this
# one-off credential helper for it, and the helper reads it from the
# environment. The empty helper first drops the configured ones (gh, a
# credential manager), so they don't answer with another account's login.
export "${tokenEnvVarName?}"
credentialHelper="!f() { test \$1 = get && echo username=x-access-token && echo password=\$${tokenEnvVarName}; }; f"
gitWithToken="git -c credential.helper= -c 'credential.helper=${credentialHelper}'"
pullUrlNoToken="https://github.com/${repoOwner}/${repoName}"

# No token in these, so the displayed command is the one that runs
pullCommandActual="${gitWithToken} pull ${pullUrlNoToken} ${currentBranch} && ${syncCommand}"
pullCommandDisplay="$pullCommandActual"
rebaseCommandActual="${gitWithToken} pull --rebase ${pullUrlNoToken} ${currentBranch} && ${syncCommand}"
rebaseCommandDisplay="$rebaseCommandActual"

if [[ -n "$OutputOnly" ]]; then
  echo "$pullCommandDisplay"
else
  #echo "Executing: $pullCommandActual"
  printf "%bExecuting:%b %s\n" "$BLUE" "$RESET" "$pullCommandDisplay"
  # stderr is shown as usual and also kept in pullErrFile, so a divergent-branches
  # failure can be told apart from other failures.
  pullErrFile="$(mktemp)"
  trap 'rm -f "$pullErrFile"' EXIT
  if ! ( set -o pipefail; eval "$pullCommandActual" 2>&1 1>&3 3>&- | tee "$pullErrFile" >&2 ) 3>&1; then
    if ! grep -q "reconcile divergent branches" "$pullErrFile"; then
      error "Pull of $currentBranch from $repoOwner/${repoName%.git} failed."
      exit 1
    fi
    printf "%bBranches have diverged. Pull via rebase? [y/N]:%b " "$YELLOW" "$RESET"
    read -r answer
    case "${answer,,}" in
      y|yes) ;;
      *)
        error "Pull of $currentBranch from $repoOwner/${repoName%.git} failed (rebase declined)."
        exit 1
        ;;
    esac
    printf "%bExecuting:%b %s\n" "$BLUE" "$RESET" "$rebaseCommandDisplay"
    if ! eval "$rebaseCommandActual"; then
      error "Rebase pull of $currentBranch from $repoOwner/${repoName%.git} failed."
      exit 1
    fi
  fi
  printf "%bPulled %s from %s/%s.%b\n" "$GREEN" "$currentBranch" "$repoOwner" "${repoName%.git}" "$RESET"
fi

