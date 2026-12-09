#!/bin/bash
# test-ci-trigger.sh
# scripts/ci-trigger.sh（CI の運用の宣言 .claude-harness/ci.json を PR の宛先 origin/<base> から読む。#363）を、
# 一時 git リポジトリ（bare の origin と clone）の上で実際に動かして検証する。
#   - 宣言が無い・trigger キーが無い -> per-push（警告なし）
#   - per-push / after-merge -> その値（警告なし）
#   - 壊れた JSON・知らない値（受け付けない before-merge を含む）・オブジェクトでない・文字列でない -> 警告を 1 つ出して per-push
#   - 作業ブランチではなく origin/<base> から読む（作業ツリー・HEAD の宣言は使わない）
#   - origin から base を取れない -> 警告を出して per-push（CI を飛ばす側には倒さない）
#   - 宛先に無いときだけ利用者の home（<根>/<owner>/<repo>/ci.json）を読む。宛先にあれば宛先が勝つ（#433）
#   - run の始めに控えた home の宣言と違えば exit 3（per-push にも倒さない）
#   - 引数の誤りは exit 2
#
# 実行方法: bash scripts/tests/test-ci-trigger.sh

set -u

TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET_SCRIPT="${TEST_DIR}/../ci-trigger.sh"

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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/test-ci-trigger.XXXXXX")"
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

# 利用者の home の宣言の置き場を一時ディレクトリへ向ける（本物の ~/.claude-harness を読まない）。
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

# set_base_decl <内容 | -（宣言を消す）>: origin/main の宣言を差し替える（作業ブランチとは別に main へ積んで push する）。
set_base_decl() {
  local content="$1"
  git -C "$REPO" checkout -q main
  if [ "$content" = "-" ]; then
    git -C "$REPO" rm -q --ignore-unmatch .claude-harness/ci.json >/dev/null
  else
    mkdir -p "$REPO/.claude-harness"
    printf '%s\n' "$content" >"$REPO/.claude-harness/ci.json"
    git -C "$REPO" add .claude-harness/ci.json
  fi
  git -C "$REPO" commit -q --allow-empty -m "decl"
  git -C "$REPO" push -q origin main
}

# run_trigger <base>: REPO の中で ci-trigger.sh を走らせ、stdout を OUT、stderr を ERR、終了コードを RC に入れる。
run_trigger() {
  RC=0
  OUT="$(cd "$REPO" && bash "$TARGET_SCRIPT" --base "$1" 2>"$WORK/err")" || RC=$?
  ERR="$(cat "$WORK/err")"
}

warning_count() { grep -c '^Warning:' <<<"$ERR" || true; }

echo "=== 宣言が無い・キーが無い -> per-push（警告なし） ==="
{
  set_base_decl "-"
  run_trigger main
  assert_eq "宣言なし: exit 0" "0" "$RC"
  assert_eq "宣言なし: trigger は per-push" "per-push" "$(jq -r '.trigger' <<<"$OUT")"
  assert_eq "宣言なし: declared は false" "false" "$(jq -r '.declared' <<<"$OUT")"
  assert_eq "宣言なし: source は none" "none" "$(jq -r '.declaration.source' <<<"$OUT")"
  assert_eq "宣言なし: 警告なし" "0" "$(warning_count)"
  assert_eq "宣言なし: 読んだ版の ref" "origin/main" "$(jq -r '.declaration.ref' <<<"$OUT")"
  assert_eq "宣言なし: 読んだ版の commit は origin/main" "$(git -C "$REPO" rev-parse origin/main)" "$(jq -r '.declaration.commit' <<<"$OUT")"

  set_base_decl '{}'
  run_trigger main
  assert_eq "キーなし ({}): trigger は per-push" "per-push" "$(jq -r '.trigger' <<<"$OUT")"
  assert_eq "キーなし ({}): declared は true" "true" "$(jq -r '.declared' <<<"$OUT")"
  assert_eq "キーなし ({}): 警告なし" "0" "$(warning_count)"
}

echo ""
echo "=== per-push / after-merge -> その値（警告なし） ==="
{
  set_base_decl '{"trigger": "per-push"}'
  run_trigger main
  assert_eq "per-push: trigger" "per-push" "$(jq -r '.trigger' <<<"$OUT")"
  assert_eq "per-push: 警告なし" "0" "$(warning_count)"

  set_base_decl '{"trigger": "after-merge"}'
  run_trigger main
  assert_eq "after-merge: exit 0" "0" "$RC"
  assert_eq "after-merge: trigger" "after-merge" "$(jq -r '.trigger' <<<"$OUT")"
  assert_eq "after-merge: declared" "true" "$(jq -r '.declared' <<<"$OUT")"
  assert_eq "after-merge: warning は空" "" "$(jq -r '.warning' <<<"$OUT")"
  assert_eq "after-merge: 警告なし" "0" "$(warning_count)"
  assert_eq "after-merge: stdout は JSON 1 つ" "1" "$(jq -s 'length' <<<"$OUT")"
}

echo ""
echo "=== 壊れた宣言 -> 警告を 1 つ出して per-push ==="
{
  for bad in '{"trigger": "after-merge"' '{"trigger": "nightly"}' '["after-merge"]' '{"trigger": true}' '{"trigger": "after-merge"} {"trigger": "per-push"}' '{"trigger": "After-Merge"}' '{"trigger": "before-merge"}'; do
    set_base_decl "$bad"
    run_trigger main
    assert_eq "壊れた宣言 [${bad}]: exit 0" "0" "$RC"
    assert_eq "壊れた宣言 [${bad}]: trigger は per-push" "per-push" "$(jq -r '.trigger' <<<"$OUT")"
    assert_eq "壊れた宣言 [${bad}]: 警告は 1 つ" "1" "$(warning_count)"
    assert_eq "壊れた宣言 [${bad}]: JSON の warning も空でない" "true" "$(jq -r '.warning != ""' <<<"$OUT")"
  done
  # 知らないキーは無視する（trigger だけを読む）。キーが増えた将来の宣言を古い版が読んでも per-push に落ちないように。
  set_base_decl '{"trigger": "after-merge", "note": "x"}'
  run_trigger main
  assert_eq "知らないキーは無視: trigger は after-merge" "after-merge" "$(jq -r '.trigger' <<<"$OUT")"
  assert_eq "知らないキーは無視: 警告なし" "0" "$(warning_count)"
}

echo ""
echo "=== 作業ブランチではなく origin/<base> から読む ==="
{
  set_base_decl "-"
  git -C "$REPO" checkout -q -b feature/x
  mkdir -p "$REPO/.claude-harness"
  printf '%s\n' '{"trigger": "after-merge"}' >"$REPO/.claude-harness/ci.json"
  git -C "$REPO" add .claude-harness/ci.json
  git -C "$REPO" commit -q -m "branch decl"
  run_trigger main
  assert_eq "作業ブランチに after-merge・宛先に宣言なし -> per-push" "per-push" "$(jq -r '.trigger' <<<"$OUT")"

  # 宛先に after-merge・作業ブランチ（HEAD）に per-push -> after-merge。
  git -C "$REPO" checkout -q main
  set_base_decl '{"trigger": "after-merge"}'
  git -C "$REPO" checkout -q feature/x
  printf '%s\n' '{"trigger": "per-push"}' >"$REPO/.claude-harness/ci.json"
  git -C "$REPO" commit -q -am "branch per-push"
  run_trigger main
  assert_eq "宛先に after-merge・作業ブランチに per-push -> after-merge" "after-merge" "$(jq -r '.trigger' <<<"$OUT")"

  # 手元の origin/main が古くても、remote の最新を取り直して読む。
  git -C "$REPO" checkout -q main
  set_base_decl '{"trigger": "per-push"}'
  git -C "$REPO" update-ref refs/remotes/origin/main HEAD~1   # 手元の追跡ブランチを 1 つ前（after-merge）へ戻す
  run_trigger main
  assert_eq "手元の origin/main が古くても、取り直した最新（per-push）を読む" "per-push" "$(jq -r '.trigger' <<<"$OUT")"
}

echo ""
echo "=== base を取れない -> 警告を出して per-push ==="
{
  run_trigger no-such-branch
  assert_eq "存在しない base: exit 0" "0" "$RC"
  assert_eq "存在しない base: trigger は per-push" "per-push" "$(jq -r '.trigger' <<<"$OUT")"
  assert_eq "存在しない base: 警告は 1 つ" "1" "$(warning_count)"
}

echo ""
echo "=== 宛先に無いときだけ home の宣言を読む（#433） ==="
{
  git -C "$REPO" checkout -q main
  set_base_decl "-"
  # origin の URL を GitHub の形にし（<owner>/<repo> を求める元）、取得は insteadOf で手元の bare へ向ける。
  git -C "$REPO" config url."$ORIGIN".insteadOf "https://github.com/acme/widget.git"
  git -C "$REPO" remote set-url origin "https://github.com/acme/widget.git"
  home_file="$HARNESS_HOME_DECLARATIONS_DIR/acme/widget/ci.json"
  mkdir -p "$(dirname "$home_file")"
  printf '%s\n' '{"trigger": "after-merge"}' >"$home_file"
  run_trigger main
  assert_eq "home だけ: exit 0" "0" "$RC"
  assert_eq "home だけ: trigger は after-merge" "after-merge" "$(jq -r '.trigger' <<<"$OUT")"
  assert_eq "home だけ: source は home" "home" "$(jq -r '.declaration.source' <<<"$OUT")"
  assert_eq "home だけ: path は home の絶対パス" "$home_file" "$(jq -r '.declaration.path' <<<"$OUT")"
  want_sha="$(if command -v sha256sum >/dev/null 2>&1; then sha256sum; else shasum -a 256; fi <"$home_file" | cut -d' ' -f1)"
  assert_eq "home だけ: sha256 は home のファイルの sha256" "$want_sha" "$(jq -r '.declaration.sha256' <<<"$OUT")"

  set_base_decl '{"trigger": "per-push"}'
  run_trigger main
  assert_eq "宛先と home の両方: 宛先（per-push）が勝つ" "per-push" "$(jq -r '.trigger' <<<"$OUT")"
  assert_eq "宛先と home の両方: source は base" "base" "$(jq -r '.declaration.source' <<<"$OUT")"
  assert_eq "宛先と home の両方: path はリポジトリの中のパス" ".claude-harness/ci.json" "$(jq -r '.declaration.path' <<<"$OUT")"
  assert_eq "宛先から読んだとき sha256 を足さない（形は source だけ増える）" "false" "$(jq -r '.declaration | has("sha256")' <<<"$OUT")"

  # run の途中で home の宣言を変えると止まる（per-push にも倒さない）。
  set_base_decl "-"
  printf '%s\n' '{"trigger": "per-push"}' >"$home_file"
  export HARNESS_RUN_DIR="$WORK/run"
  mkdir -p "$HARNESS_RUN_DIR"
  run_trigger main
  assert_eq "控えと同じ home の宣言: exit 0" "0" "$RC"
  assert_eq "控えを run ディレクトリに作る" "true" "$([ -f "$HARNESS_RUN_DIR/declarations/home.json" ] && echo true || echo false)"
  printf '%s\n' '{"trigger": "after-merge"}' >"$home_file"
  run_trigger main
  assert_eq "run の途中で home の宣言を変えた: exit 3" "3" "$RC"
  assert_eq "run の途中で home の宣言を変えた: stdout は空" "" "$OUT"
  assert_eq "run の途中で home の宣言を変えた: 理由を stderr に出す" "true" "$(grep -q 'changed during the run' <<<"$ERR" && echo true || echo false)"
  unset HARNESS_RUN_DIR
  git -C "$REPO" remote set-url origin "$ORIGIN"
  rm -rf "$HARNESS_HOME_DECLARATIONS_DIR"
}

echo ""
echo "=== 引数の誤り -> exit 2 ==="
{
  RC=0; (cd "$REPO" && bash "$TARGET_SCRIPT" >/dev/null 2>&1) || RC=$?
  assert_eq "--base なし -> exit 2" "2" "$RC"
  RC=0; (cd "$REPO" && bash "$TARGET_SCRIPT" --base '-x' >/dev/null 2>&1) || RC=$?
  assert_eq "--base が - で始まる -> exit 2" "2" "$RC"
  RC=0; (cd "$REPO" && bash "$TARGET_SCRIPT" --base 'a b' >/dev/null 2>&1) || RC=$?
  assert_eq "--base に空白 -> exit 2" "2" "$RC"
  RC=0; (cd "$REPO" && bash "$TARGET_SCRIPT" --nope >/dev/null 2>&1) || RC=$?
  assert_eq "知らない引数 -> exit 2" "2" "$RC"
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
