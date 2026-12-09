#!/bin/bash
# lib/declarations.sh
# リポジトリの宣言（.claude-harness/<名前>。quality-gate.json・ci.json・promotion-gate.json）の読み方を 1 つにそろえる（#433）。
#
# 読む順:
#   1. PR の宛先（呼び出し側が取り直した origin/<base> のコミット）の .claude-harness/<名前>。在ればこれだけを使う（今までどおり）
#   2. 宛先に無いときだけ、利用者の home の <根>/<owner>/<repo>/<名前>
#      <根> は $HARNESS_HOME_DECLARATIONS_DIR（絶対パス）、無ければ $HOME/.claude-harness/repos。
#      <owner>/<repo> は origin の URL（git config remote.origin.url。insteadOf で書き換える前の値）から求める。
#      https・http・ssh・git の URL と、scp の形（git@github.com:owner/repo.git）を読む。求められない（ローカルのパス等）ときは
#      home を見ない（宣言が無いのと同じ）。
#
# 守り方（home の宣言を run の途中で書き換えてゲートを弱められないようにする）:
#   runtime は run を始めるときに `bash lib/declarations.sh snapshot` を run を始めたディレクトリで呼び、home の 3 つの宣言の
#   在る・無いと sha256 を run ディレクトリ（$HARNESS_RUN_DIR）の declarations/home.json に控える。
#   以降、宛先に宣言が無くて home を見るたびに、控えと照らす（パス・在る無い・sha256）。違えば宣言を使わずに 3 を返す（fail-closed）。
#   控えの無い run（この仕組みより前の版で始めた run）では、最初に home を見たときに控えを作る。
#   $HARNESS_RUN_DIR が無い（runtime の外で直接呼んだ）ときは照らさない。
#
# 関数（source して使う）:
#   decl_read <名前> <宛先のコミット> : 宣言を読み、次の変数に入れる。0（読めた・無いと分かった）/ 1（読めない・控えを作れない）/
#                                    3（home の宣言が run の始めから変わった）。1・3 は stderr に理由を出す。
#     DECL_SOURCE    base | home | none（どちらにも無い）
#     DECL_CONTENT   宣言の中身（none のときは空）
#     DECL_SHA256    中身の sha256（none のときは空）
#     DECL_HOME_PATH home の置き場の絶対パス（<owner>/<repo> を求められないときは空）
#   decl_home_root / decl_repo_slug / decl_home_path <名前> / decl_snapshot <出力のパス>
#
# 直接実行: bash lib/declarations.sh snapshot  （$HARNESS_RUN_DIR/declarations/home.json を書く。既にあれば書き換えない）

DECL_DIR=".claude-harness"
DECL_HOME_FILES=(quality-gate.json ci.json promotion-gate.json)
DECL_SNAPSHOT_REL="declarations/home.json"
DECL_SNAPSHOT_SCHEMA="harness.home-declarations/v1"

# decl_sha256 は stdin の sha256（macOS は shasum、Linux は sha256sum）。
decl_sha256() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum | cut -d' ' -f1
  else
    shasum -a 256 | cut -d' ' -f1
  fi
}

# decl_home_root は home の宣言の根を出す。根が決まらない（HOME も環境変数も無い）ときは何も出さずに 0。
# 環境変数が絶対パスでなければ 1（相対パスは作業ディレクトリで意味が変わるので使わない）。
decl_home_root() {
  if [ -n "${HARNESS_HOME_DECLARATIONS_DIR:-}" ]; then
    if [[ "$HARNESS_HOME_DECLARATIONS_DIR" != /* ]]; then
      echo "Error: HARNESS_HOME_DECLARATIONS_DIR must be an absolute path, got '${HARNESS_HOME_DECLARATIONS_DIR}'" >&2
      return 1
    fi
    printf '%s' "${HARNESS_HOME_DECLARATIONS_DIR%/}"
  elif [ -n "${HOME:-}" ]; then
    printf '%s' "${HOME%/}/.claude-harness/repos"
  fi
}

# decl_repo_slug は origin の URL から <owner>/<repo> を出す。求められなければ何も出さずに 0。
decl_repo_slug() {
  local url rest path owner repo
  url="$(git config --get remote.origin.url 2>/dev/null)" || return 0
  case "$url" in
    https://* | http://* | ssh://* | git://*)
      rest="${url#*://}"
      [[ "$rest" == */* ]] || return 0
      path="${rest#*/}" ;;
    /* | ./* | ../* | file://*) return 0 ;;
    *:*)
      rest="${url%%:*}"
      [[ "$rest" == */* ]] && return 0 # コロンより前に / があるのはローカルのパス
      path="${url#*:}" ;;
    *) return 0 ;;
  esac
  path="${path#/}"
  path="${path%/}"
  path="${path%.git}"
  [[ "$path" == */* ]] || return 0
  owner="${path%%/*}"
  repo="${path#*/}"
  [[ "$repo" == */* ]] && return 0
  local seg
  for seg in "$owner" "$repo"; do
    [[ "$seg" =~ ^[A-Za-z0-9_.-]+$ ]] || return 0
    [ "$seg" = "." ] || [ "$seg" = ".." ] && return 0
  done
  printf '%s/%s' "$owner" "$repo"
}

# decl_home_path <名前> は home の置き場の絶対パスを出す。根か <owner>/<repo> が決まらなければ何も出さずに 0。
decl_home_path() {
  local root slug
  root="$(decl_home_root)" || return 1
  slug="$(decl_repo_slug)"
  if [ -n "$root" ] && [ -n "$slug" ]; then
    printf '%s/%s/%s' "$root" "$slug" "$1"
  fi
}

# decl_file_sha256 <パス> はファイルの sha256 を出す。無ければ何も出さずに 0。在るのに読めない・計算できなければ 1。
decl_file_sha256() {
  local f="$1" sha
  if [ ! -e "$f" ] && [ ! -L "$f" ]; then
    return 0
  fi
  if [ ! -f "$f" ] || [ ! -r "$f" ]; then
    echo "Error: the home declaration ${f} exists but is not a readable file" >&2
    return 1
  fi
  sha="$(decl_sha256 <"$f")" || return 1
  if ! [[ "$sha" =~ ^[0-9a-f]{64}$ ]]; then
    echo "Error: cannot compute the sha256 of ${f} (got '${sha}'; sha256sum or shasum is required)" >&2
    return 1
  fi
  printf '%s' "$sha"
}

# decl_snapshot <出力のパス> は home の宣言の控えを書く（一時ファイルから mv。既にあれば書き換えずに 0）。
decl_snapshot() {
  local out="$1" root slug name path sha files="{}" tmp
  if [ -f "$out" ]; then
    return 0
  fi
  root="$(decl_home_root)" || return 1
  slug="$(decl_repo_slug)"
  for name in "${DECL_HOME_FILES[@]}"; do
    path="" sha=""
    if [ -n "$root" ] && [ -n "$slug" ]; then
      path="${root}/${slug}/${name}"
      sha="$(decl_file_sha256 "$path")" || return 1
    fi
    files="$(jq -c --arg n "$name" --arg p "$path" --arg s "$sha" \
      '.[$n] = {path: (if $p == "" then null else $p end), sha256: (if $s == "" then null else $s end)}' <<<"$files")" || return 1
  done
  mkdir -p "$(dirname "$out")" || return 1
  tmp="$(mktemp "${out}.XXXXXX")" || return 1
  if ! jq -n --arg schema "$DECL_SNAPSHOT_SCHEMA" --arg root "$root" --arg slug "$slug" --argjson files "$files" \
    '{schema: $schema, root: (if $root == "" then null else $root end), repo: (if $slug == "" then null else $slug end), files: $files}' >"$tmp"; then
    rm -f "$tmp"
    return 1
  fi
  mv -f "$tmp" "$out"
}

# decl_pin_check <名前> <パス> <sha256 | 空（無い）> は home の宣言を run の控えと照らす。0（同じ・照らさない）/ 1 / 3（違う）。
decl_pin_check() {
  local name="$1" path="$2" sha="$3" run_dir="${HARNESS_RUN_DIR:-}" snap entry want_path want_sha
  [ -n "$run_dir" ] || return 0
  if [[ "$run_dir" != /* ]] || [ ! -d "$run_dir" ]; then
    echo "Error: HARNESS_RUN_DIR ('${run_dir}') is not an existing absolute directory; the harness runtime sets it to the run directory, where the home declarations are pinned" >&2
    return 1
  fi
  snap="${run_dir}/${DECL_SNAPSHOT_REL}"
  if [ ! -f "$snap" ]; then
    decl_snapshot "$snap" || { echo "Error: cannot write the pin of the home declarations to ${snap}" >&2; return 1; }
  fi
  if ! entry="$(jq -c -e --arg n "$name" --arg schema "$DECL_SNAPSHOT_SCHEMA" \
    'select(.schema == $schema) | .files[$n] | select(type == "object")' "$snap" 2>/dev/null)"; then
    echo "Error: the pin of the home declarations ${snap} has no entry for ${name}" >&2
    return 1
  fi
  want_path="$(jq -r '.path // ""' <<<"$entry")"
  want_sha="$(jq -r '.sha256 // ""' <<<"$entry")"
  if [ "$want_path" != "$path" ] || [ "$want_sha" != "$sha" ]; then
    # 理由は最後の行に置く（runtime は stderr の末尾だけを記録に残す）。
    echo "Error: pin of the home declarations: ${snap}; at the start: path '${want_path:-none}', sha256 '${want_sha:-absent}'; now: sha256 '${sha:-absent}'" >&2
    echo "Error: the home declaration ${path} changed during the run; it is not used (start a new run to use the changed declaration)" >&2
    return 3
  fi
  return 0
}

# decl_read <名前> <宛先のコミット> は宛先 → home の順に宣言を読む（ヘッダの説明）。
decl_read() {
  local name="$1" commit="$2" rel="${DECL_DIR}/$1" path sha rc
  DECL_SOURCE="none" DECL_CONTENT="" DECL_SHA256="" DECL_HOME_PATH=""
  if [ -z "$commit" ]; then
    echo "Error: decl_read needs the commit of the base" >&2
    return 1
  fi
  if git cat-file -e "${commit}:${rel}" 2>/dev/null; then
    DECL_CONTENT="$(git cat-file blob "${commit}:${rel}")" || { echo "Error: cannot read ${rel} at ${commit}" >&2; return 1; }
    sha="$(git cat-file blob "${commit}:${rel}" | decl_sha256)"
    if ! [[ "$sha" =~ ^[0-9a-f]{64}$ ]]; then
      echo "Error: cannot compute the sha256 of ${rel} (got '${sha}'; sha256sum or shasum is required)" >&2
      return 1
    fi
    DECL_SOURCE="base" DECL_SHA256="$sha"
    return 0
  fi
  path="$(decl_home_path "$name")" || return 1
  [ -n "$path" ] || return 0
  DECL_HOME_PATH="$path"
  # 写しを作ってから、写しの sha256 を照らし、写しの中身を使う（照らした版と使う版を同じにする）。
  local copy
  copy="$(mktemp "${TMPDIR:-/tmp}/harness-decl.XXXXXX")" || { echo "Error: cannot create a temporary file" >&2; return 1; }
  if [ -e "$path" ] || [ -L "$path" ]; then
    if [ ! -f "$path" ] || ! cat "$path" >"$copy" 2>/dev/null; then
      rm -f "$copy"
      echo "Error: the home declaration ${path} exists but is not a readable file" >&2
      return 1
    fi
    sha="$(decl_file_sha256 "$copy")" || { rm -f "$copy"; return 1; }
  else
    sha=""
  fi
  decl_pin_check "$name" "$path" "$sha"
  rc=$?
  if [ "$rc" -ne 0 ] || [ -z "$sha" ]; then
    rm -f "$copy"
    return "$rc"
  fi
  DECL_CONTENT="$(cat "$copy")"
  rm -f "$copy"
  DECL_SOURCE="home" DECL_SHA256="$sha"
  return 0
}

if [ "${BASH_SOURCE[0]}" = "${0}" ]; then
  set -u -o pipefail
  case "${1:-}" in
    snapshot)
      if ! command -v jq >/dev/null 2>&1; then
        echo "Error: jq is required but was not found in PATH" >&2
        exit 1
      fi
      run_dir="${HARNESS_RUN_DIR:-}"
      if [[ "$run_dir" != /* ]] || [ ! -d "$run_dir" ]; then
        echo "Error: HARNESS_RUN_DIR ('${run_dir}') is not an existing absolute directory" >&2
        exit 1
      fi
      decl_snapshot "${run_dir}/${DECL_SNAPSHOT_REL}"
      exit $?
      ;;
    *)
      echo "usage: declarations.sh snapshot" >&2
      exit 2
      ;;
  esac
fi
