#!/bin/zsh
# Everything a release needs, in order; it stops at the first thing that is wrong.
#   zsh Tools/release.sh check                                  test, build dist/NotchUser.zip and check it. Publishes nothing.
#   zsh Tools/release.sh publish "NotchUser 1.2 — …" notes.md   the same, then GitHub and the Homebrew cask.
set -eo pipefail
cd "$(dirname "$0")/.."
MODE=${1:-check} TITLE=${2:-} NOTES=${3:-}
REPO=Magnumja/NotchUser
TAP=${TAP:-../homebrew-tap}
VERSION=$(sed -n 's/^VERSION=//p' build.sh)
TAG=v$VERSION
fail() { echo "stop: $*" >&2; exit 1 }
# A connection that stalls gives up instead of waiting forever.
push() { GIT_TERMINAL_PROMPT=0 git -C "$1" -c http.lowSpeedLimit=1000 -c http.lowSpeedTime=25 push -q origin main }
case $MODE in
  check) ;;
  publish) [ -n "$TITLE" ] && [ -s "$NOTES" ] || fail 'publish needs a title and a file with the notes' ;;
  *) fail "unknown: $MODE" ;;
esac

echo "== $TAG: the repository"
[ "$(git branch --show-current)" = main ] || fail "not on main"
[ -z "$(git status --porcelain --untracked-files=no)" ] || fail "there are changes that aren't committed"
git fetch -q origin
git merge-base --is-ancestor origin/main HEAD || fail "origin/main has commits that aren't here"
[ -z "$(git ls-remote --tags origin "refs/tags/$TAG")" ] || fail "$TAG is already out: change VERSION in build.sh"
for F in README.md README.pt-BR.md; do grep -qF "${VERSION%.0}" $F || fail "$F doesn't mention ${VERSION%.0}"; done
[ -z "$(git log --format='%ae%n%ce' origin/main..HEAD | grep -v '@users.noreply.github.com$' || true)" ] || fail "a commit to be pushed has a personal email"
HEAD_SHA=$(git rev-parse HEAD)

echo "== build and tests"
LOGS=$(mktemp -d)
zsh build.sh release > $LOGS/build.log 2>&1 &
BUILD=$!
ls Tests/test_*.py | LOGS=$LOGS xargs -P 4 -I{} sh -c 'n=$(basename {}); python3 {} > "$LOGS/$n.log" 2>&1 && touch "$LOGS/$n.ok" || echo "failed: {} (see $LOGS/$n.log)"'
wait $BUILD || fail "the build failed: $LOGS/build.log"
TESTS=$(ls Tests/test_*.py | wc -l | tr -d ' ')
PASSED=$(find $LOGS -name '*.ok' | wc -l | tr -d ' ')
[ "$PASSED" = "$TESTS" ] || fail "$PASSED of $TESTS tests passed"
echo "$PASSED of $TESTS tests passed"

echo "== the package"
APP=$LOGS/unzipped/NotchUser.app
ditto -xk dist/NotchUser.zip $LOGS/unzipped
[ "$(defaults read $APP/Contents/Info CFBundleShortVersionString)" = $VERSION ] || fail "the app has another version"
ARCHS=" $(lipo -archs $APP/Contents/MacOS/NotchUser) "
[[ $ARCHS == *" arm64 "* && $ARCHS == *" x86_64 "* ]] || fail "an architecture is missing"
codesign --verify --deep --strict $APP || fail "the signature is broken"
SUM=$(shasum -a 256 dist/NotchUser.zip | cut -d' ' -f1)
[ "$(git rev-parse HEAD)" = $HEAD_SHA ] && [ -z "$(git status --porcelain --untracked-files=no)" ] || fail "the code changed while this ran"
echo "$SUM"
if [ $MODE = check ]; then echo "ok: $TAG is ready"; exit 0; fi

echo "== GitHub"
[ -z "$(git -C $TAP status --porcelain)" ] || fail "$TAP has changes that aren't committed"
push .
[ "$(git ls-remote origin refs/heads/main | cut -f1)" = $HEAD_SHA ] || fail "main wasn't pushed"
gh release create $TAG dist/NotchUser.zip -R $REPO --target $HEAD_SHA --title "$TITLE" --notes-file "$NOTES" --latest
curl -fsSL -m 120 --retry 3 -o $LOGS/public.zip https://github.com/$REPO/releases/download/$TAG/NotchUser.zip
[ "$(shasum -a 256 $LOGS/public.zip | cut -d' ' -f1)" = $SUM ] || fail "the published file isn't the one built here"

echo "== Homebrew"
git -C $TAP pull -q --ff-only
sed -i '' -e "s/^  version \".*\"/  version \"$VERSION\"/" -e "s/^  sha256 \".*\"/  sha256 \"$SUM\"/" $TAP/Casks/notchuser.rb
EMAIL=$(git log -1 --format=%ae)
GIT_AUTHOR_EMAIL=$EMAIL GIT_COMMITTER_EMAIL=$EMAIL git -C $TAP commit -qm "notchuser $VERSION" Casks/notchuser.rb
push $TAP
gh api repos/Magnumja/homebrew-tap/contents/Casks/notchuser.rb --jq .content | base64 -d | grep -qF "$SUM" || fail "the cask wasn't updated"
echo "ok: $TAG is out"
