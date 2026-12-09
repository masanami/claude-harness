#!/bin/bash
# quality-gate.sh --base <ブランチ>
#
# ticket ワークフローの quality（#326）。push するコミットに対して品質ゲートを機械で回し、結果をコミットの SHA と一緒に返す。
#   1. 作業ツリーに未コミットの変更が無いことを確かめ、HEAD を控える（検査したものとコミットを一致させる）
#   2. 宣言 .claude-harness/quality-gate.json を PR の宛先（origin/<base>）から読む。作業ツリーからは読まない
#      （実装した子が同じ PR の中で宣言を書き換えてゲートを弱められないようにするため。宣言を足す PR 自身では効かない）。
#      宛先に無いときだけ、利用者の home の ~/.claude-harness/repos/<owner>/<repo>/quality-gate.json を読む（#433。
#      読み方・置き場・守り方は plugin/scripts/lib/declarations.sh。run の始めに控えた sha256 と違えば止まる）
#   3. 宣言の lint・typecheck・test を plugin/scripts/quality-check-runner.sh に --auto-fix なしで渡す（コミットの後に作業ツリーを変えない）
#   4. 実行の後も HEAD と作業ツリーが変わっていないことを確かめる
#
# 宣言の形: {"lint": "<コマンド>", "typecheck": "<コマンド>", "test": "<コマンド>"}（どれも省略可。値は runner と同じ約束:
# シェルを介さず、plugin/scripts/config/command-allowlist.txt に載った実行系だけ）。このリポジトリでは {"test": "make check"}。
# ゲートの値は {"cmd": "<コマンド>", "dir": "<ディレクトリ>"} でもよく、最上位の "dir" は全ゲートの既定（ゲートの dir が優先。#436）。
# dir はリポジトリのルートからの相対パスで、runner が検査する（'..'・絶対パス・'~'・実在しない・リンクで外へ出るものは exit 4）。
# どちらも無いゲートはルート（"."）で実行し、記録（gates.gates.<名前>.dir）に実行したディレクトリを残す。
#
# stdout に JSON を 1 つ出す（schemas/quality-gate.json）。result は pass | fail | undeclared。ゲートが落ちても exit 0。
#   fail: ゲートが落ちた。failure_excerpt に、落ちたゲートの出力の末尾（4000 バイトまで）を載せる（fix へ渡す）
#   undeclared: 宣言が無い・JSON として読めない・知らないキーや形の違う値がある・ゲートが 1 つも走らない（runner の exit 3）・
#               コマンドの形か実行するディレクトリが拒否された（runner の exit 4）。message に直し方を載せる
# 実行のエラー（未コミットの変更・base を取得できない・runner が JSON を返さない・実行中に HEAD や作業ツリーが変わった・
# home の宣言が run の始めから変わった）は
# stderr に理由を出して非 0 で終わる（runtime は step_error にする。fail-closed）。
# runner の置き場は runtime が HARNESS_SCRIPTS_DIR で渡す。git は PATH のものを使う。

set -u -o pipefail

decl_path=".claude-harness/quality-gate.json"
excerpt_bytes=4000
base=""
usage="usage: quality-gate.sh --base <branch>"
while [ $# -gt 0 ]; do
  case "$1" in
    --base)
      if [ $# -lt 2 ]; then echo "Error: $1 needs a value ($usage)" >&2; exit 2; fi
      base="$2"; shift 2 ;;
    *) echo "Error: unknown argument '$1' ($usage)" >&2; exit 2 ;;
  esac
done
if [ -z "$base" ] || [[ "$base" == -* ]] || ! [[ "$base" =~ ^[A-Za-z0-9._/-]+$ ]]; then
  echo "Error: --base must be a branch name, got '${base}'" >&2
  exit 2
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "Error: jq is required but was not found in PATH" >&2
  exit 1
fi
runner="${HARNESS_SCRIPTS_DIR:-}/quality-check-runner.sh"
if [ -z "${HARNESS_SCRIPTS_DIR:-}" ] || [ ! -f "$runner" ]; then
  echo "Error: quality-check-runner.sh not found (HARNESS_SCRIPTS_DIR='${HARNESS_SCRIPTS_DIR:-}')" >&2
  exit 1
fi
declarations="${HARNESS_SCRIPTS_DIR}/lib/declarations.sh"
if [ ! -f "$declarations" ]; then
  echo "Error: lib/declarations.sh not found (HARNESS_SCRIPTS_DIR='${HARNESS_SCRIPTS_DIR}')" >&2
  exit 1
fi
# shellcheck source=../../../plugin/scripts/lib/declarations.sh
source "$declarations"

# failed_output は runner の stderr から、落ちたゲート（gates.<名前>.status が fail）の区間だけを取り出す。runner はゲートごとに
# `--- <名前>: <コマンド> ---` から `--- <名前> exit: <N> ---` までに出力を書き、1 つが落ちても残りのゲートを実行するので、
# 末尾だけを取ると、後に通ったゲートの出力で落ちたゲートの出力が押し出される。区間が見つからなければ stderr 全体を返す。
failed_output() {
  local gates_json="$1" file="$2" names
  names="$(jq -r '.gates | to_entries[] | select(.value.status == "fail") | .key' <<<"$gates_json" | tr '\n' ' ')"
  local out
  out="$(awk -v names=" ${names}" '
    /^--- [a-z]+: / { label = substr($2, 1, length($2) - 1); inside = (index(names, " " label " ") > 0) }
    inside { print }
    /^--- [a-z]+ exit: [0-9]+ ---$/ { inside = 0 }
  ' "$file")"
  if [ -n "$out" ]; then
    printf '%s\n' "$out"
  else
    cat "$file"
  fi
}

# tree_state は HEAD と、未コミットの変更（追跡外のファイルを含む。.gitignore のものは除く）の一覧。
tree_state() {
  git rev-parse HEAD && git status --porcelain --untracked-files=all
}

head="$(git rev-parse --verify -q HEAD)" || { echo "Error: cannot read HEAD in $(pwd)" >&2; exit 1; }
before="$(tree_state)" || { echo "Error: cannot read the working tree state" >&2; exit 1; }
if [ -n "$(git status --porcelain --untracked-files=all)" ]; then
  echo "Error: the working tree has uncommitted changes; the quality gate checks a commit, so commit them first:" >&2
  git status --short --untracked-files=all >&2
  exit 1
fi

# 宣言は PR の宛先の最新から読む（remote の base を取り直す。取れなければ古い版で黙って続けない）。
ref="refs/remotes/origin/${base}"
if ! git fetch -q origin "+refs/heads/${base}:${ref}" >&2; then
  echo "Error: cannot fetch the base '${base}' from origin" >&2
  exit 1
fi
base_commit="$(git rev-parse --verify -q "${ref}^{commit}")" || { echo "Error: ${ref} is not a commit" >&2; exit 1; }

# 宣言は宛先 → home の順に読む（lib/declarations.sh）。読めない・home の宣言が run の始めから変わったときは止まる（fail-closed）。
decl_read quality-gate.json "$base_commit" || exit 1
decl="$DECL_CONTENT"
decl_sha="$DECL_SHA256"
decl_source="$DECL_SOURCE"
# 記録の path は、宛先から読んだ（・どちらにも無い）ときはリポジトリの中のパス、home から読んだときは絶対パス。
where="origin/${base}（${base_commit}）の ${decl_path}"
if [ "$decl_source" = "home" ]; then
  decl_record_path="$DECL_HOME_PATH"
  where="home の ${DECL_HOME_PATH}（origin/${base}〔${base_commit}〕に宣言が無いため）"
else
  decl_record_path="$decl_path"
fi

emit() {
  # emit <result> <decl_sha256> <gates JSON または null> <failure_excerpt> <message>
  jq -n --arg result "$1" --arg sha "$head" --arg base "$base" --arg source "$decl_source" \
    --arg path "$decl_record_path" --arg ref "origin/${base}" --arg commit "$base_commit" --arg dsha "$2" \
    --argjson gates "$3" --arg excerpt "$4" --arg message "$5" \
    '{result: $result, commit_sha: $sha, base: $base,
      declaration: {source: $source, path: $path, ref: $ref, commit: $commit, sha256: $dsha},
      gates: $gates, failure_excerpt: $excerpt, message: $message}'
}

if [ -n "$DECL_HOME_PATH" ]; then
  home_hint="利用者の home（${DECL_HOME_PATH}）"
else
  home_hint='利用者の home（~/.claude-harness/repos/<owner>/<repo>/quality-gate.json。origin の URL から <owner>/<repo> を求められないリポジトリでは読まない）'
fi
how_to="宣言を置く（例: {\"test\": \"make check\"}。値はシェルを介さずに実行され、plugin/scripts/config/command-allowlist.txt に載った実行系だけが通る。下のディレクトリで実行するなら {\"test\": {\"cmd\": \"npm test\", \"dir\": \"web\"}}。dir はリポジトリのルートからの相対パスで、'..'・絶対パス・'~' は使えない）か、pre-commit 等で同じゲートが既に回るなら、ワークフローの上書き（.claude-harness/overrides/ticket.yaml）で quality を省く（docs/harness-runtime-overrides.md §5.2）。宣言は PR の宛先から読むので、宣言を足すコミットを先に ${base} へ入れてから再実行する。リポジトリにコミットしたくなければ、${home_hint}に置いて新しい run を始める（宛先に宣言が無いときだけ読む）"

if [ "$decl_source" = "none" ]; then
  emit undeclared "" null "" "品質ゲートのコマンドの宣言 ${decl_path} が PR の宛先 origin/${base}（${base_commit}）にも、${home_hint}にも無い。${how_to}"
  exit 0
fi
# JSON の値がちょうど 1 つで、それがオブジェクトであること（複数の値を並べた宣言は、どれを読んだかが曖昧になるので拒否する）。
# ゲートの値は文字列か {"cmd": 文字列, "dir": 文字列（省略可）}。最上位の dir は文字列。
if ! jq -s -e 'length == 1 and (.[0] | type == "object"
      and ((keys - ["lint", "typecheck", "test", "dir"]) | length == 0)
      and ((has("dir") | not) or (.dir | type == "string"))
      and all(to_entries[] | select(.key != "dir") | .value;
              type == "string"
              or (type == "object" and ((keys - ["cmd", "dir"]) | length == 0)
                  and (.cmd | type == "string") and ((has("dir") | not) or (.dir | type == "string")))))' <<<"$decl" >/dev/null 2>&1; then
  emit undeclared "$decl_sha" null "" "${where} が宣言の形になっていない（JSON のオブジェクト 1 つで、キーは lint・typecheck・test と既定の dir、ゲートの値は文字列か {\"cmd\": 文字列, \"dir\": 文字列}、dir は文字列）。${how_to}"
  exit 0
fi

# 実行するディレクトリは ゲートの dir → 最上位の dir → ルート（"."）の順。検査は runner が実行の前に行う（違反は exit 4）。
args=()
for gate in lint typecheck test; do
  cmd="$(jq -r --arg g "$gate" '.[$g] | if type == "object" then .cmd else (. // "") end' <<<"$decl")"
  if [ -n "$cmd" ]; then
    # 末尾の改行も値のうち（$(...) に削らせない。制御文字を含む dir は runner が拒否する）。
    dir="$(jq -j --arg g "$gate" '(if (.[$g] | type) == "object" then .[$g].dir else null end) // .dir // "."' <<<"$decl"; printf x)"
    dir="${dir%x}"
    args+=("--${gate}" "$cmd" "--${gate}-dir" "$dir")
  fi
done

errf="$(mktemp "${TMPDIR:-/tmp}/quality-gate.XXXXXX")" || { echo "Error: cannot create a temporary file" >&2; exit 1; }
trap 'rm -f "$errf"' EXIT
out="$(bash "$runner" ${args[@]+"${args[@]}"} 2>"$errf")"
rc=$?
cat "$errf" >&2

after="$(tree_state)" || { echo "Error: cannot read the working tree state after the gates" >&2; exit 1; }
if [ "$after" != "$before" ]; then
  echo "Error: the quality gates changed HEAD or the working tree (before: ${head}); the result would not belong to the commit:" >&2
  git status --short --untracked-files=all >&2
  exit 1
fi

gates="null"
if [ -n "$out" ] && jq -e 'type == "object" and has("result")' <<<"$out" >/dev/null 2>&1; then
  gates="$out"
fi
case "$rc" in
  0)
    if [ "$gates" = "null" ] || [ "$(jq -r '.result' <<<"$gates")" != "pass" ]; then
      echo "Error: quality-check-runner.sh exited 0 without a pass result" >&2
      exit 1
    fi
    emit pass "$decl_sha" "$gates" "" ""
    ;;
  1)
    if [ "$gates" = "null" ] || [ "$(jq -r '.result' <<<"$gates")" != "fail" ]; then
      echo "Error: quality-check-runner.sh exited 1 without a fail result (an argument error?)" >&2
      exit 1
    fi
    emit fail "$decl_sha" "$gates" "$(failed_output "$gates" "$errf" | tail -c "$excerpt_bytes")" ""
    ;;
  3)
    emit undeclared "$decl_sha" "$gates" "" "${where} に、実行するゲート（lint・typecheck・test）が 1 つも無い。何も検査していない状態を通過とは扱わない。${how_to}"
    ;;
  4)
    emit undeclared "$decl_sha" null "" "${where} のコマンドか実行するディレクトリが拒否された: $(tail -c "$excerpt_bytes" "$errf" | tr '\n' ' ')。${how_to}"
    ;;
  *)
    echo "Error: quality-check-runner.sh failed (exit ${rc})" >&2
    exit 1
    ;;
esac
