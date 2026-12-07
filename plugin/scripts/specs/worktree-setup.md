# worktree-setup.sh / worktree-cleanup.sh の出力仕様（正本）

`skills/para-impl/SKILL.md` Phase 3（複数Issue時のworktree・作業ブランチ作成）とPhase 10（クリーンアップ）を切り出した決定的スクリプト（Issue #45）。resume時のキャッシュ安定性（固定スクリプト呼び出し）と、worktree作成・削除の冪等性をコードで保証する。gh は呼ばない（gh非依存）。

## `scripts/worktree-setup.sh [--detach] <issue番号 | 鍵> <branch名> <base> [worktree_root]`

第 1 引数は Issue の番号（数字だけ。鍵は `issue-<数字>` になり、出力も動きも従来と同じ）か、鍵（`issue-<n>`・`task-<n>`・`pr-<n>`。n は数字）。鍵は作業ツリーの場所とブランチの名前の両方に使う。それ以外の値は exit 1。

stdout JSON:
```json
{
  "issue": 45,
  "key": "issue-45",
  "branch": "feature/issue-45-xxx",
  "base": "main",
  "worktree_path": "/path/to/xxx-worktrees/issue-45",
  "created": true,
  "reused": false,
  "branch_existed": false
}
```

| フィールド | 型 | 意味 |
|---|---|---|
| `issue` | number \| null | 鍵が `issue-<n>` のときだけ n、ほか（`task-<n>`・`pr-<n>`）は `null` |
| `key` | string | 名前の鍵（`issue-<n>`・`task-<n>`・`pr-<n>`） |
| `branch` | string | `{type}/<鍵>-{ケバブケース説明}`（例: `feature/issue-45-xxx`・`feature/task-12-xxx`）形式（type: feature/fix/refactor/docs/hotfix）でなければ拒否する。type・説明の意味的な決定は呼び出し側（LLM）の責務で、本スクリプトはパターン検証のみ行う |
| `worktree_path` | string | `worktree_root`省略時は `<リポジトリの1つ上の階層>/<リポジトリ名>-worktrees/<鍵>`（Issue の番号なら `issue-{issue番号}`）。symlink経由のTMPDIR（macOSの `/tmp`→`/private/tmp`等）でも `git worktree list` の記録と一致するよう実体パスへ正規化してから使う |
| `created` | bool | このスクリプト呼び出しで新規に `git worktree add` を実行したか |
| `reused` | bool | `worktree_path` が既に**同一ブランチ**の登録済みworktreeだったため、新規作成せず再利用したか（resume時の冪等性） |
| `branch_existed` | bool | 指定ブランチがローカル/リモートに既に存在していたか（前回の途中失敗でブランチだけ作成済み等）。存在する場合は `-b` せず既存ブランチをそのままcheckoutする |

**`--detach`**（第 1 引数。runtime の `reflect` が、すでにある PR のブランチを検証する作業ツリーに使う）: 既に origin にあるブランチを、**checkout しない形（detached。`git worktree add --detach <場所> origin/<branch>`）**で作業ツリーにする。作った側の作業ツリー（`/impl`・`/para-impl` の `issue-<n>`）が同じブランチを checkout したままでも作れる。

- ブランチ名の形（`{type}/<鍵>-{説明}`）は検査しない。ブランチが origin に無ければ exit 非0（作業ツリーは作らない）。base の確認・fetch は通常と同じ
- 出力は上の JSON に `"detached": true` を足したもの（`branch` は渡したブランチ、`branch_existed` は常に `true`）
- `worktree_path` が登録済みの detached の作業ツリーなら `reused: true`（誰が作ったかは見ない。呼び出し側が見分ける）。ブランチを checkout した登録済みの作業ツリーなら「already registered for a different branch」で exit 非0、未登録のディレクトリなら通常と同じく exit 非0
- `--detach` を付けないときの出力・動きは変えない

挙動の要点:

- `worktree_path` が**別ブランチ**の登録済みworktree、または**git worktreeに未登録の任意のディレクトリ**（stale等）の場合は、自動解決せず致命的エラーとして exit 非0（無条件の上書きはしない）
- base の存在確認は `git ls-remote --heads origin refs/heads/<base>` の出力に `refs/heads/<base>` と**完全一致する行があるか**だけで行う（gh非依存）。存在しなければ exit 非0。既存ブランチ（`branch_existed`）のリモート側の確認も同じ判定を使う
  - ls-remote のパターンは末尾一致（パス要素単位）のため、素の `<base>` を渡すと `feature/<base>` のような別ブランチにも一致し、`<base>` が無くても「在る」と誤判定する（Issue #271）
- base と、リモートにだけ在る既存ブランチ（`--detach` のブランチも）は、取り込み先を明示した `git fetch origin +refs/heads/<b>:refs/remotes/origin/<b>` で取ってから `origin/<b>` を起点に作業ツリーを作る。クローンの取得の設定（`remote.origin.fetch`）がそのブランチを含まない形（`git clone --single-branch` 等の main だけを取る形）でも作れる。取得の設定は変えない（Issue #430）。既存ブランチの fetch が通らなければ exit 非0
- gh呼び出しは一切行わない。git操作の失敗・jq不在は stderr にメッセージを出し exit 非0
- **worktreeロック（CodeRabbit指摘対応。Issue #45）**: `git fetch`/`git worktree add` を含む共有 `.git` への書き込み区間を、mkdirのatomic性を使った簡易ロック（`<git-common-dir>/claude-harness-worktree-ops.lock`）で保護する。`scripts/worktree-cleanup.sh` の `git worktree remove` も同じロックディレクトリを取り合うため、両スクリプトが理論上同時に実行されても直列化される。既定で最大60秒待機し（`WORKTREE_LOCK_WAIT_SECONDS`）、120秒（`WORKTREE_LOCK_STALE_SECONDS`）を超えて保持されたロックはプロセスクラッシュ等による解放漏れとみなし奪取する。**一次的な保証は呼び出し側（リード）が各Issueについて逐次実行する運用規律**（`skills/para-impl/references/star-parallel.md`）であり、本ロックはその規律が守られなかった場合の防御第二層

## `scripts/worktree-cleanup.sh <worktree_path> [--force|--skip-if-dirty]`

stdout JSON:
```json
{"worktree_path": "...", "removed": true, "skipped": false, "dirty": false, "reason": null}
```

| フィールド | 型 | 意味 |
|---|---|---|
| `removed` | bool | `git worktree remove` を実行し削除できたか |
| `skipped` | bool | `--skip-if-dirty` 指定時に dirty のため削除をスキップしたか |
| `dirty` | bool | `git status --short` が非空（未コミット差分あり）だったか |
| `reason` | string \| null | スキップ理由（`"dirty_worktree_skipped"`）。それ以外は `null` |

挙動の要点:

- **既定（フラグ省略）は保護優先**: dirty な worktree の削除は拒否し exit 非0（failure worktree の保護は呼び出し側の判断に委ねる設計。無条件削除をデフォルトにしない）
- `--force`: dirty かどうかに関わらず `git worktree remove --force` で強制削除する
- `--skip-if-dirty`: dirty なら削除せず `skipped: true` で正常終了（exit 0）。クリーンなら通常どおり削除する。複数worktreeを一括処理するループから、dirtyな1件だけを安全にスキップしたい場合に使う
- gh は呼ばない。worktree_path が存在しない・`git worktree remove` 失敗・jq不在は stderr にメッセージを出し exit 非0
- **worktreeロック**: `git worktree remove` の実行区間は `worktree-setup.sh` と**同一のロックディレクトリ**（上記参照）で保護される（`--skip-if-dirty` によるスキップ判定等、git writeを伴わない箇所はロック不要のため対象外）
