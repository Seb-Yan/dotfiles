#!/usr/bin/env bash
# Provision an independent checkout without switching the active GitHub account.
set -euo pipefail
umask 077

fail() {
  printf 'Private setup: %s\n' "$1" >&2
  exit 1
}

owner=${1:-}
[[ $# == 1 && "$owner" =~ ^[a-zA-Z0-9][a-zA-Z0-9-]*$ ]] ||
  fail "usage: scripts/setup-private.sh GITHUB_LOGIN"
cd "$(dirname "${BASH_SOURCE[0]}")/.."
root=$(pwd -P)
[[ $(git rev-parse --show-toplevel) == "$root" ]] || fail "expected a Git checkout"
tracked=$(git ls-files -- private)
[[ -z "$tracked" ]] || fail "private is already tracked by the outer repository"
git check-ignore -q -- private || fail "missing ignore rule for private"
[[ ! -L private ]] || fail "private is a symlink"

repo="$owner/dotfiles-private"
url="https://github.com/$repo.git"
verify_checkout() {
  [[ -d private/.git && ! -L private/.git ]] || fail "private is not an independent checkout"
  [[ $(git -C private rev-parse --show-toplevel) == "$root/private" ]] || fail "unexpected checkout root"
  [[ $(git -C private remote get-url --all origin) == "$url" ]] || fail "unexpected origin"
  [[ $(git -C private remote get-url --push --all origin) == "$url" ]] || fail "unexpected push URL"
}

if [[ -e private ]]; then
  verify_checkout
fi

command -v gh >/dev/null || fail "install GitHub CLI and sign in first"
unset GH_TOKEN GITHUB_TOKEN
token=$(gh auth token --hostname github.com --user "$owner") || fail "sign in to github.com as $owner"
[[ -n "$token" ]] || fail "missing GitHub credential"
identity=$(GH_TOKEN="$token" gh api --hostname github.com "repos/$repo" --jq '[.full_name,.visibility] | join(" ")')
unset token
[[ "$identity" == "$repo private" ]] || fail "cannot verify private repository identity"

if [[ -e private ]]; then
  echo "Verified existing private checkout. No files changed."
  exit 0
fi

# Restrict the keychain lookup to this GitHub repository. Store no token in Git.
scope="credential.$url"
helper="!f() { [ \"\$1\" = get ] || return 0; printf 'username=%s\\n' '$owner'; gh auth token --hostname github.com --user '$owner' | sed 's/^/password=/'; }; f"
GIT_TERMINAL_PROMPT=0 git clone -c credential.useHttpPath=true \
  -c "$scope.helper=" -c "$scope.helper=$helper" -- "$url" private
verify_checkout
echo "Private checkout ready."
