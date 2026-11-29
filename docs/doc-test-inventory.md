# 文書を読む試験の棚卸し（Issue #425）

`plugin/scripts/tests/` の試験のうち、リポジトリ内の文書（`docs/`・`plugin/scripts/specs/`・`plugin/skills/`・`plugin/agents/` の `.md` とテンプレート）の中身を読んで合否を決めるものを分けた記録。判定の基準は [AI駆動開発の方針](./ai-driven-development-strategy.md) 4.6 にある。

**本棚卸しは分類だけを行い、試験は削除も変更もしていない。** 「文言を縛る」に分けたものを残すか消すかは別に判断する。分類は棚卸し時点のもので、試験を足し引きしたときに自動では更新されない。

## 分け方

判定は assert の単位で行う（1 つのファイルに複数の区分が混ざる）。

| 区分 | 見分け方 |
|---|---|
| **A. 例外（コードと文書の食い違いを照らす）** | 照らす値を**コード**（スクリプト内の表・定数・出力しうる値・ワークフロー定義・実行結果）から取る。コードだけを変えて文書を直し忘れると落ちる |
| **B. 文言を縛る** | 期待する文言・見出し・語・表の中身を**テストに直接書き**、文書に在る（または無い）ことを読むだけ。真理値表を、製品のコードではなくテスト内に書いた参照実装と照らすものもここに入れる |
| **C. どちらにも当たらない** | 照らす値をコードから取らないが、特定の文言も縛らない。C1: 文書どうし・文書と現物の照合（正本から切り出した定型文と各コピーの一致、表と実ファイルの集合の一致、参照先の実在）。C2: 実行時テキストの形の検査（書いてはいけない実行形の走査、frontmatter の構成、分量） |

C は例外（A）には当たらない。ただし、コードを持たない実行時テキスト（スキル・エージェント定義）では、C1・C2 が壊れ（コピーの取りこぼし、実在しない参照、許可に一致しない実行形）を見つける場合がある。B と同じに扱うかは決めていない。

## ファイル別の分類

節の記号（`(A-1)` 等）は各試験の中の見出しである。

| 試験 | A. 例外 | B. 文言を縛る | C. どちらにも当たらない |
|---|---|---|---|
| `test-preflight.sh` | (A) severity 表の、スクリプトと仕様の双方向一致 | なし | C2: (H2) のうち、同梱の `CLAUDE.md.template` に harness 固有語が無いことの走査（残りはスクリプトの振る舞いの試験） |
| `test-promotion-decision.sh` | スクリプトから抽出した blockers が、仕様の語彙表に全部載っている | 仕様に載っているべき terms・blockers の語をテストに直接並べる検査、(10-b) スキル本文の文の有無 | なし |
| `test-merge-risk.sh` | 仕様の理由コード表と、スクリプトの理由コードの一致 | (6) `/pr-merge` の節にある文・コマンドの形・行数 | なし |
| `test-retirement-sweep.sh` | 仕様の既定の除外値が、スクリプトの定数と一致する | 戦略の文書に語が在る検査、仕様の表の見出し行、error の語をテストに直接並べて仕様を読む検査 | なし |
| `test-group-acceptance-criteria.sh` | なし | (14) テストに直接並べた語が、仕様と実装の双方に在る（コードに足した語は拾わない）。末尾の、`/promote-verify` とエージェント定義の文の有無 | なし |
| `test-runtime-agent-structured-output.sh` | runtime のワークフロー定義が指定する `agent:` が、エージェント定義の `tools` で型付きの出力を返せる | なし | なし |
| `test-spec-slices.sh` | (S-7) テンプレートを `spec-lint` に掛け、新しい節のプレースホルダが検出される | (S-1)〜(S-6) テンプレート・スキル・エージェント定義の見出しと文の有無 | (S-6) の参照先の指し先 |
| `test-cleanup-review-diff.sh` | (c) のうち、スキル本文の作成形の名前を、スクリプトが実際に受け付ける（作成形はテストにも直接書いている） | (c) の `mktemp` の行の有無 | C2: (c) 素の `rm` の指示が無いこと・ランチャー形の走査 |
| `test-command-spec.sh` | なし | 末尾の、仕様と利用者向け文書の見出し・語の有無（`exit code 4` 等） | なし |
| `test-quality-check-runner.sh` | なし | 末尾の、仕様・スキル・エージェント定義の `skip` の扱いの文の有無 | なし |
| `test-claude-md-template.sh` | なし | (A) 節の有無、(F) 末尾の案内の文 | C2: (B)〜(E) テンプレートを置換した生成物の行数とプレースホルダの網羅（利用者のリポジトリへ生成する成果物の形） |
| `test-acceptance-criteria-granularity.sh` | なし | (A-1)(A-3)(A-4)(A-7 の末尾)(A-8) 見出し・定型文の不変コア・台帳の語・判定側の文 | C1: (A-2)(A-5)(A-6)(A-7) 正本の定型文とコピーの一致、適用先の表と現物の一致 |
| `test-runtime-text-conventions.sh` | なし | (R-1)(R-3)(R-4)(R-8)(R-10) | C1: (R-2)(R-5)(R-6)(R-7)(R-9) |
| `test-defect-class-catalog.sh` | なし | (E-4)(E-6)、(E-7) の真理値表（参照実装はテスト内）、(E-8)、(E-9) の文の有無 | C1: (E-1)〜(E-3)(E-5)(E-10)、(E-9) の接続先の実在。C2: (E-9) の `tools` 行 |
| `test-self-review-convergence.sh` | なし | (C-2)(C-3)(C-5)(C-7)、(C-4) の真理値表（参照実装はテスト内） | C1: (C-1)(C-6) |
| `test-description-conventions.sh` | なし | (D-1) の引用の固定 | C1: (D-3)(D-4) 実在するスキル・台帳と現物の一致。C2: (D-2)(D-5) `description` の構造 |
| `test-doc-discovery-fallback.sh` | なし | 不変コアの文・旧い書き方の語の有無（ほぼ全節） | C1: 対象ファイルの一覧と、語に言及するファイルの集合の突き合わせ |
| `test-foreground-subagent-spawn.sh` | なし | (F-1)(F-3)(F-4) | C2: (F-2) 起動を指示する行がすべて `run_in_background: false` を持つ |
| `test-impl-primitive.sh` | なし | (A)〜(F) のスキル本文の文・見出しの有無、(D) の真理値表（参照実装はテスト内）。(E) の「最大3回」は `ticket` ワークフローの上限とも照らすが、両方の値をテストに直接書く（上限をコードから取れば A にできる）。ワークフローの定義だけを読む assert は文書を読まないので分類しない | なし |
| `test-para-impl-join-gate.sh` | なし | (1)〜(5)(7)〜(9) の文の有無、(6)(6b) の決定表（参照実装はテスト内） | なし |
| `test-skeptic-discipline.sh` | なし | 5 つのエージェント定義の正準文の有無 | C1: 粒度基準ブロックの 2 ファイルの一致 |
| `test-surface-audit.sh` | なし | (A)(B)(C)(E)〜(H)、(D) の文の有無と禁止語の走査 | C2: (D) の `tools` 行が読み取り専用 |
| `test-path-conventions.sh` | なし | (v) 誤った説明の再出現、(ix)(x) 定型の注記の不変コア | C1: (xi) 参照の解決。C2: (i)〜(iv)(vi)〜(viii)(xii) |

## 対象外にした試験

上の表に無い試験は、一時ディレクトリに作った fixture を使うスクリプトの振る舞いの試験か、文書でないファイル（JSON・スクリプト・`LICENSE`）を読む試験である。`test-read-plugin-doc.sh` は実在する参照ファイルを読むが、配送した本文が原本とバイト一致するかを確かめる試験で、文書の中身は合否に使わないため対象外にした。

## 傾向

- **A に当たる assert を持つのは** `test-preflight.sh`・`test-promotion-decision.sh`・`test-merge-risk.sh`・`test-retirement-sweep.sh`・`test-runtime-agent-structured-output.sh`・`test-spec-slices.sh`・`test-cleanup-review-diff.sh` の 7 本で、多くは同じファイルに B も持つ。ファイル単位で消すと A も消える。
- **B が大半を占めるのは**、実行時テキストの規約を固定する試験（`test-spec-slices.sh`・`test-surface-audit.sh`・`test-para-impl-join-gate.sh`・`test-impl-primitive.sh`・`test-doc-discovery-fallback.sh`・`test-skeptic-discipline.sh` 等）である。
- B の中には、過去の欠陥の再発（呼び出し側の文とスクリプトの判定式の食い違い等）を止める目的で足したものがある。消す場合は、同じ食い違いを A の形（値をコードから取る）にできるかを先に確かめる。
