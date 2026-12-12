#!/usr/bin/env bash

RESET='\033[0m'
RED='\033[31m'
GREEN='\033[32m'
YELLOW='\033[33m'
BLUE='\033[34m'
DARKGRAY='\033[90m'

error() { printf "%b%s%b\n" "$RED" "$1" "$RESET"; }

# Regenerate and commit the diff files for the repos listed below (dwm, dmenu,
# st, awsm, ...) before pushing. Off by default; turn on with --diff.
GenerateDiffs=false
OutputOnly=false

function Usage() {
  cat <<EOF
Usage: $(basename "$0") [--diff] [--output-only]
       $(basename "$0") help | --help | -h

Push the current branch to GitHub using a token from the environment
(GITHUB_TOKEN, or ALT_GITHUB_TOKEN for archornf repos). The token is never on
a command line: a one-off git credential helper reads it from the environment.

Options:
  -d, --diff         Regenerate and commit the diff files for repos that have
                     them (dwm, dmenu, st, dwmblocks, awsm, stk-code,
                     AzerothCore/TrinityCore NPCBots) before pushing.
                     Default: $GenerateDiffs
  -o, --output-only  Print the commands instead of running them.
  -h, --help, help   Show this help.
EOF
}

# ${1,,}: lowercase, so HELP / --Help / -H also work
case "${1,,}" in
  help|--help|-h)
    Usage
    exit 0
    ;;
esac

for arg in "$@"; do
  case "$arg" in
    -d|--diff) GenerateDiffs=true ;;
    -o|--output-only) OutputOnly=true ;;
    *)
      error "Unknown argument: $arg" >&2
      Usage >&2
      exit 1
      ;;
  esac
done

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

commands=()

function AddUpstreamIfMissing() {
  local upstreamUrl="$1"
  local existingUpstream
  existingUpstream="$(git remote get-url upstream 2>/dev/null)"
  if [[ -z "$existingUpstream" ]]; then
    commands+=("git remote add upstream $upstreamUrl")
    printf "%bupstream url did NOT exist... Added: %s%b\n" "$YELLOW" "$upstreamUrl" "$RESET"
  else
    printf "%bupstream url already added: %s%b\n" "$DARKGRAY" "$upstreamUrl" "$RESET"
  fi
}

if [[ "$GenerateDiffs" == "true" ]]; then
  if [[ "$repoOwner" == "ornfelt" ]]; then
    #case "$repoName" in
    case "${repoName%.git}" in
      "dwm")
        AddUpstreamIfMissing "https://git.suckless.org/dwm"
        commands+=('git fetch --all')
        commands+=('git diff upstream/master..HEAD -- . ":(exclude)*.diff" > diff_upstream.diff')
        commands+=('git diff origin/bkp -- . ":(exclude)*.diff" ":(exclude)config.def.h" ":(exclude).gitignore" ":(exclude)patches/**" ":(exclude)patches_git/**" > diff_bkp.diff')
        commands+=('git diff origin/new -- . ":(exclude)*.diff" ":(exclude)config.def.h" ":(exclude).gitignore" ":(exclude)patches/**" ":(exclude)patches_git/**" > diff_new.diff')
        commands+=('git add -- diff_upstream.diff diff_bkp.diff diff_new.diff')
        commands+=('git commit -m "update diff files"')
        ;;
      "dmenu")
        AddUpstreamIfMissing "https://git.suckless.org/dmenu"
        commands+=('git fetch --all')
        commands+=('git diff upstream/master..HEAD -- . ":(exclude)*.diff" > diff_upstream.diff')
        commands+=('git diff origin/bkp -- . ":(exclude)*.diff" ":(exclude)config.def.h" ":(exclude).gitignore" ":(exclude)patches/**" ":(exclude)patches_git/**" > diff_bkp.diff')
        commands+=('git add -- diff_upstream.diff diff_bkp.diff')
        commands+=('git commit -m "update diff files"')
        ;;
      "st")
        AddUpstreamIfMissing "https://git.suckless.org/st"
        commands+=('git fetch --all')
        commands+=('git diff upstream/master..HEAD -- . ":(exclude)*.diff" > diff_upstream.diff')
        commands+=('git diff bkp -- . ":(exclude)*.diff" ":(exclude)config.def.h" ":(exclude).gitignore" ":(exclude)patches/**" ":(exclude)patches_git/**" > diff_bkp.diff')
        commands+=('git add -- diff_upstream.diff diff_bkp.diff')
        commands+=('git commit -m "update diff files"')
        ;;
      "dwmblocks")
        AddUpstreamIfMissing "https://github.com/torrinfail/dwmblocks"
        commands+=('git fetch --all')
        commands+=('git diff upstream/master..HEAD -- . ":(exclude)*.diff" > diff_upstream.diff')
        commands+=('git add -- diff_upstream.diff')
        commands+=('git commit -m "update diff files"')
        ;;
      "awsm")
        AddUpstreamIfMissing "https://github.com/lcpz/awesome-copycats"
        commands+=('git fetch --all')
        # The repo's own gen_diffs.sh owns this logic; it also covers the vendored
        # claude_usage/ tree, which has no remote here and so cannot be reached by
        # a plain git diff. Delegating keeps one implementation instead of two that
        # drift (they already had: ...master here vs ..HEAD there).
        commands+=('(cd "$(git rev-parse --show-toplevel)" && ./gen_diffs.sh)')
        commands+=('git add -- diff_upstream.diff diff_bkp.diff diff_tarneaux.diff diff_claude_usage.diff')
        commands+=('git commit -m "update diff files"')
        ;;
      "stk-code")
        AddUpstreamIfMissing "https://github.com/supertuxkart/stk-code"
        commands+=('git fetch upstream')
        commands+=('git diff upstream/master..HEAD -- . ":(exclude)*.diff" > diff_upstream.diffx')
        commands+=('git diff 3f125f6^! > changes.diffx')
        commands+=('git add -- diff_upstream.diffx changes.diffx')
        commands+=('git commit -m "update diff files"')
        ;;
      *)
        # Nothing
        ;;
    esac
  fi

  if [[ "${repoName%.git}" == "AzerothCore-wotlk-with-NPCBots" ]]; then
    AddUpstreamIfMissing "https://github.com/trickerer/AzerothCore-wotlk-with-NPCBots"
    commands+=('git fetch upstream')
    if [[ "$currentBranch" == "linux" ]]; then
      #commands+=('git diff upstream/npcbots_3.3.5...linux -- . ":(exclude)*.conf" ":(exclude)*.patch" ":(exclude)*.diffx" | tee acore.diffx')
      commands+=('git diff upstream/npcbots_3.3.5...linux -- . ":(exclude)*.conf" ":(exclude)*.patch" ":(exclude)*.diffx" > acore.diffx')
    else
      #commands+=('git diff upstream/npcbots_3.3.5...npcbots_3.3.5 -- . ":(exclude)*.conf" ":(exclude)*.patch" ":(exclude)*.diffx" | tee acore.diffx')
      commands+=('git diff upstream/npcbots_3.3.5...npcbots_3.3.5 -- . ":(exclude)*.conf" ":(exclude)*.patch" ":(exclude)*.diffx" > acore.diffx')
    fi
      commands+=('git add -- acore.diffx')
      commands+=('git commit -m "update diff files"')
  fi

  if [[ "${repoName%.git}" == "TrinityCore-3.3.5-with-NPCBots" ]]; then
    AddUpstreamIfMissing "https://github.com/trickerer/TrinityCore-3.3.5-with-NPCBots"
    commands+=('git fetch upstream')
    #commands+=('git diff upstream/npcbots_3.3.5...npcbots_3.3.5 -- . ":(exclude)*.conf" ":(exclude)*.patch" ":(exclude)*.diffx" | tee tcore.diffx')
    commands+=('git diff upstream/npcbots_3.3.5...npcbots_3.3.5 -- . ":(exclude)*.conf" ":(exclude)*.patch" ":(exclude)*.diffx" > tcore.diffx')
    commands+=('git add -- tcore.diffx')
    commands+=('git commit -m "update diff files"')
  fi
fi

if [[ "$OutputOnly" == "true" ]]; then
  for cmd in "${commands[@]}"; do
    echo "$cmd"
  done
else
  for cmd in "${commands[@]}"; do
    printf "%bExecuting:%b %s\n" "$BLUE" "$RESET" "$cmd"
    eval "$cmd"
  done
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

if [[ "${repoName%.git}" == "my_notes" ]]; then
    tokenEnvVarName="GITHUB_TOKEN"
fi

tokenValue="${!tokenEnvVarName}"

if [[ -z "$tokenValue" ]]; then
  error "No token found for repository owner: $repoOwner"
  exit 1
fi

# Pushing to a URL instead of to origin doesn't update origin/<branch>, so git
# would keep saying the branch is ahead. Update it after a successful push,
# like pushing to origin does.
syncCommand="git update-ref refs/remotes/origin/${currentBranch} refs/heads/${currentBranch}"
# A URL push never sets an upstream either, and without one git status doesn't
# compare the branch with origin at all. Set it once origin/<branch> exists.
if ! git rev-parse -q --verify '@{u}' >/dev/null 2>&1; then
  syncCommand+=" && git branch --set-upstream-to=origin/${currentBranch}"
fi

# The token stays off the command line: git asks this one-off credential
# helper for it, and the helper reads it from the environment. A token in the
# push URL shows up wherever the command line does (ps / /proc, an error or a
# trace that echoes the command, Windows PowerShell 5.1's record of git's
# stderr). The empty helper first drops the configured ones (a credential
# manager or store), so they neither answer with another account's login (a
# 403) nor store the token. The helper is the one git_push.ps1 uses, which has
# no double quotes in it (PowerShell 5.1 drops them from native arguments).
export "${tokenEnvVarName?}"
credentialHelper="!f() { test \$1 = get && echo username=x-access-token && echo password=\$${tokenEnvVarName}; }; f"
pushUrlNoToken="https://github.com/${repoOwner}/${repoName}"
pushArgs=(-c credential.helper= -c "credential.helper=${credentialHelper}" push "$pushUrlNoToken" "$currentBranch")
pushCommandDisplay="git -c credential.helper= -c 'credential.helper=${credentialHelper}' push ${pushUrlNoToken} ${currentBranch} && ${syncCommand}"

if [[ "$OutputOnly" == "true" ]]; then
  echo "$pushCommandDisplay"
else
  printf "%bExecuting:%b %s\n" "$BLUE" "$RESET" "$pushCommandDisplay"
  if ! { git "${pushArgs[@]}" && eval "$syncCommand"; }; then
    error "Push of $currentBranch to $repoOwner/${repoName%.git} failed."
    exit 1
  fi
  printf "%bPushed %s to %s/%s.%b\n" "$GREEN" "$currentBranch" "$repoOwner" "${repoName%.git}" "$RESET"
fi

# dots and dotfiles share one commit message. Once dots is pushed with it,
# empty both copies so the next commit starts from a blank message.
dotsDir="$HOME/Downloads/dots"
dotsMessage="$dotsDir/commit_message.txt"
dotfilesMessage="$HOME/Downloads/dotfiles/commit_message.txt"
if [[ "$OutputOnly" != "true" \
      && "$(git rev-parse --show-toplevel 2>/dev/null)" -ef "$dotsDir" \
      && -s "$dotsMessage" && -f "$dotfilesMessage" ]] \
   && cmp -s "$dotsMessage" "$dotfilesMessage"; then
  : > "$dotsMessage"
  : > "$dotfilesMessage"
  printf "%bCleared commit_message.txt in dots and dotfiles.%b\n" "$GREEN" "$RESET"
fi
