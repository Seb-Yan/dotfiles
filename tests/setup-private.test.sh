#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp" GIT_CONFIG_NOSYSTEM=1
export PATH="$tmp/bin:$PATH"
mkdir "$tmp/bin"
cat > "$tmp/bin/gh" <<'SH'
#!/usr/bin/env bash
case "$1" in
  auth) echo fixture ;;
  api) echo "example/dotfiles-private ${VISIBILITY:-private}" ;;
  *) exit 1 ;;
esac
SH
chmod +x "$tmp/bin/gh"
dotfiles_git_init_commit "$tmp/outer"
cd "$tmp/outer"
mkdir scripts
cp "$ROOT/scripts/setup-private.sh" scripts/
cp "$ROOT/.gitignore" .
setup=./scripts/setup-private.sh

reject() {
  local output
  if output=$("$setup" example 2>&1); then
    fail "accepted $1"
  fi
  assert_contains "$output" "$1" "expected $1, got $output"
}

VISIBILITY=public reject 'cannot verify private repository identity'
ln -s missing private
reject 'symlink'
unlink private
mkdir private
echo sentinel > private/local
reject 'not an independent checkout'
git add -f private/local
reject 'already tracked'
git reset -q HEAD -- private/local
dotfiles_git_init_commit private
git -C private remote add origin https://github.com/example/other.git
reject 'unexpected origin'
git -C private remote set-url origin https://github.com/example/dotfiles-private.git
git -C private remote set-url --push origin https://github.com/example/other.git
reject 'unexpected push URL'
git -C private config --unset remote.origin.pushurl
echo pending >> private/README.md
before=$(git -C private status --porcelain)
"$setup" example
"$setup" example
[[ $(git -C private status --porcelain) == "$before" ]]
grep -qx pending private/README.md
grep -qx sentinel private/local
git add -A
[[ -z $(git ls-files -- private) ]]
pass 'private checkout and local edits remain isolated'
