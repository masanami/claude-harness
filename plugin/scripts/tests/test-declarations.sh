#!/bin/bash
# test-declarations.sh
# scripts/lib/declarations.sh（宣言 .claude-harness/<名前> を宛先 → 利用者の home の順に読む。#433）を、一時 git リポジトリの
# 上で実際に動かして検証する。
#   - origin の URL（https・ssh・scp の形）から <owner>/<repo> を求める。ローカルのパス等では求めない（home を見ない）
#   - 宛先にあれば宛先、無いときだけ home、どちらにも無ければ none（3 つの宣言で同じ。promotion-gate.json でも確かめる）
#   - home の根は HARNESS_HOME_DECLARATIONS_DIR で差し替える。相対パスは拒否する
#   - run の始めの控え（snapshot）と照らし、home の宣言が変わった・現れた・消えたら 3。同じなら 0。控えが無ければ最初に作る
#
# 実行方法: bash scripts/tests/test-declarations.sh

set -u

TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB="${TEST_DIR}/../lib/declarations.sh"

PASS_COUNT=0
FAIL_COUNT=0
FAILED_TESTS=()

assert_eq() {
  local description="$1" expected="$2" actual="$3"
  if [ "$expected" = "$actual" ]; then
    PASS_COUNT=$((PASS_COUNT + 1))
    echo "  ok - ${description}"
  else
    FAIL_COUNT=$((FAIL_COUNT + 1))
    FAILED_TESTS+=("$description")
    echo "  NG - ${description}"
    echo "       expected: ${expected}"
    echo "       actual:   ${actual}"
  fi
}

WORK="$(mktemp -d "${TMPDIR:-/tmp}/test-declarations.XXXXXX")"
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

export HARNESS_HOME_DECLARATIONS_DIR="$WORK/home-decl"
unset HARNESS_RUN_DIR
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
ORIGIN="$WORK/origin.git"
REPO="$WORK/repo"
git init -q --bare "$ORIGIN"
git init -q -b main "$REPO"
git -C "$REPO" remote add origin "$ORIGIN"
git -C "$REPO" commit -q --allow-empty -m init
git -C "$REPO" push -q origin main

sha_of() { if command -v sha256sum >/dev/null 2>&1; then sha256sum; else shasum -a 256; fi <"$1" | cut -d' ' -f1; }

# in_repo <コマンド...>: REPO の中で lib を source してコマンドを走らせる（サブシェル）。
in_repo() { (cd "$REPO" && source "$LIB" && "$@"); }

# read_decl <名前>: decl_read の結果を「rc source path sha content」の 1 行の JSON にする。
read_decl() {
  (
    cd "$REPO" && source "$LIB"
    commit="$(git rev-parse origin/main)"
    decl_read "$1" "$commit" 2>"$WORK/err"
    rc=$?
    jq -cn --arg rc "$rc" --arg s "$DECL_SOURCE" --arg p "$DECL_HOME_PATH" --arg sha "$DECL_SHA256" --arg c "$DECL_CONTENT" \
      '{rc: $rc, source: $s, home_path: $p, sha256: $sha, content: $c}'
  )
}

echo "=== origin の URL から <owner>/<repo> を求める ==="
{
  for c in "https://github.com/acme/widget.git|acme/widget" "https://github.com/acme/widget|acme/widget" \
    "https://user@github.com:8443/acme/widget.git/|acme/widget" "git@github.com:acme/widget.git|acme/widget" \
    "ssh://git@github.com/acme/widget.git|acme/widget" "git@github.com:acme/widget|acme/widget" \
    "$ORIGIN|" "file://$ORIGIN|" "https://github.com/acme|" "https://github.com/a/b/c.git|" "git@github.com:../x.git|"; do
    url="${c%|*}" want="${c##*|}"
    git -C "$REPO" remote set-url origin "$url"
    assert_eq "slug [${url}]" "$want" "$(in_repo decl_repo_slug)"
  done
  git -C "$REPO" remote set-url origin "$ORIGIN"
}

echo ""
echo "=== 宛先 → home の順（promotion-gate.json・quality-gate.json・ci.json で同じ） ==="
{
  git -C "$REPO" config url."$ORIGIN".insteadOf "https://github.com/acme/widget.git"
  git -C "$REPO" remote set-url origin "https://github.com/acme/widget.git"
  git -C "$REPO" fetch -q origin
  for name in promotion-gate.json quality-gate.json ci.json; do
    home_file="$HARNESS_HOME_DECLARATIONS_DIR/acme/widget/$name"
    rm -f "$home_file"
    r="$(read_decl "$name")"
    assert_eq "${name}: どちらにも無い -> none" "0 none" "$(jq -r '"\(.rc) \(.source)"' <<<"$r")"
    assert_eq "${name}: none でも home の置き場を出す" "$home_file" "$(jq -r '.home_path' <<<"$r")"

    mkdir -p "$(dirname "$home_file")"
    printf '%s\n' '{"from": "home"}' >"$home_file"
    r="$(read_decl "$name")"
    assert_eq "${name}: home だけ -> home" "0 home" "$(jq -r '"\(.rc) \(.source)"' <<<"$r")"
    assert_eq "${name}: home の中身" '{"from": "home"}' "$(jq -r '.content' <<<"$r")"
    assert_eq "${name}: home の sha256" "$(sha_of "$home_file")" "$(jq -r '.sha256' <<<"$r")"

    mkdir -p "$REPO/.claude-harness"
    printf '%s\n' '{"from": "base"}' >"$REPO/.claude-harness/$name"
    git -C "$REPO" add ".claude-harness/$name" && git -C "$REPO" commit -q -m "base $name" && git -C "$REPO" push -q origin main
    r="$(read_decl "$name")"
    assert_eq "${name}: 宛先と home の両方 -> base" "0 base" "$(jq -r '"\(.rc) \(.source)"' <<<"$r")"
    assert_eq "${name}: 宛先の中身" '{"from": "base"}' "$(jq -r '.content' <<<"$r")"
    git -C "$REPO" rm -q ".claude-harness/$name" && git -C "$REPO" commit -q -m "drop $name" && git -C "$REPO" push -q origin main
  done
}

echo ""
echo "=== home の根の差し替え ==="
{
  r="$(HARNESS_HOME_DECLARATIONS_DIR=relative/dir read_decl ci.json)"
  assert_eq "相対パスの根は拒否 (rc 1)" "1" "$(jq -r '.rc' <<<"$r")"
  r="$(HARNESS_HOME_DECLARATIONS_DIR= HOME="$WORK/fake-home" read_decl ci.json)"
  assert_eq "環境変数が無ければ \$HOME/.claude-harness/repos" "$WORK/fake-home/.claude-harness/repos/acme/widget/ci.json" "$(jq -r '.home_path' <<<"$r")"
}

echo ""
echo "=== run の始めの控えと照らす ==="
{
  home_file="$HARNESS_HOME_DECLARATIONS_DIR/acme/widget/promotion-gate.json"
  printf '%s\n' '{"command": ["make", "gate"]}' >"$home_file"
  rm -f "$HARNESS_HOME_DECLARATIONS_DIR/acme/widget/ci.json"
  export HARNESS_RUN_DIR="$WORK/run1"
  mkdir -p "$HARNESS_RUN_DIR"
  RC=0; (cd "$REPO" && bash "$LIB" snapshot) || RC=$?
  snap="$HARNESS_RUN_DIR/declarations/home.json"
  assert_eq "snapshot: exit 0" "0" "$RC"
  assert_eq "snapshot: repo" "acme/widget" "$(jq -r '.repo' "$snap")"
  assert_eq "snapshot: 在る宣言の sha256" "$(sha_of "$home_file")" "$(jq -r '.files["promotion-gate.json"].sha256' "$snap")"
  assert_eq "snapshot: 無い宣言は sha256 null" "null" "$(jq -r '.files["ci.json"].sha256' "$snap")"

  assert_eq "控えと同じ -> 0 home" "0 home" "$(read_decl promotion-gate.json | jq -r '"\(.rc) \(.source)"')"
  printf '%s\n' '{"command": ["true"]}' >"$home_file"
  r="$(read_decl promotion-gate.json)"
  assert_eq "run の途中で中身を変えた -> 3（中身を渡さない）" "3 none " "$(jq -r '"\(.rc) \(.source) \(.content)"' <<<"$r")"
  assert_eq "変わったことを stderr に出す" "true" "$(grep -q 'changed during the run' "$WORK/err" && echo true || echo false)"
  rm -f "$home_file"
  assert_eq "run の途中で消した -> 3" "3" "$(read_decl promotion-gate.json | jq -r '.rc')"
  printf '%s\n' '{"trigger": "after-merge"}' >"$HARNESS_HOME_DECLARATIONS_DIR/acme/widget/ci.json"
  assert_eq "run の始めに無かった宣言が現れた -> 3" "3" "$(read_decl ci.json | jq -r '.rc')"
  rm -f "$HARNESS_HOME_DECLARATIONS_DIR/acme/widget/ci.json"
  assert_eq "run の始めに無く、今も無い -> 0 none" "0 none" "$(read_decl ci.json | jq -r '"\(.rc) \(.source)"')"

  # 控えの無い run（この仕組みより前に始めた run）では、最初に home を見たときに控えを作る。
  export HARNESS_RUN_DIR="$WORK/run2"
  mkdir -p "$HARNESS_RUN_DIR"
  printf '%s\n' '{"test": "make check"}' >"$HARNESS_HOME_DECLARATIONS_DIR/acme/widget/quality-gate.json"
  assert_eq "控えが無い: 最初の読みは 0 home" "0 home" "$(read_decl quality-gate.json | jq -r '"\(.rc) \(.source)"')"
  assert_eq "控えが無い: 控えを作る" "true" "$([ -f "$HARNESS_RUN_DIR/declarations/home.json" ] && echo true || echo false)"
  printf '%s\n' '{"test": "true"}' >"$HARNESS_HOME_DECLARATIONS_DIR/acme/widget/quality-gate.json"
  assert_eq "控えが無い: 後で変えると 3" "3" "$(read_decl quality-gate.json | jq -r '.rc')"

  export HARNESS_RUN_DIR="relative/run"
  assert_eq "HARNESS_RUN_DIR が絶対パスでない -> 1" "1" "$(read_decl quality-gate.json | jq -r '.rc')"
  unset HARNESS_RUN_DIR
  assert_eq "HARNESS_RUN_DIR が無い（runtime の外）-> 照らさずに読む" "0 home" "$(read_decl quality-gate.json | jq -r '"\(.rc) \(.source)"')"

  # git の外でも snapshot は失敗しない（置き場を null として控える）。
  export HARNESS_RUN_DIR="$WORK/run3"
  mkdir -p "$HARNESS_RUN_DIR" "$WORK/not-git"
  RC=0; (cd "$WORK/not-git" && bash "$LIB" snapshot) || RC=$?
  assert_eq "git の外の snapshot: exit 0" "0" "$RC"
  assert_eq "git の外の snapshot: repo は null" "null" "$(jq -r '.repo' "$HARNESS_RUN_DIR/declarations/home.json")"
  unset HARNESS_RUN_DIR
}

echo ""
echo "=== summary ==="
echo "pass: ${PASS_COUNT}, fail: ${FAIL_COUNT}"

if [ "$FAIL_COUNT" -gt 0 ]; then
  echo "failed tests:"
  for t in "${FAILED_TESTS[@]}"; do
    echo "  - ${t}"
  done
  exit 1
fi

exit 0
