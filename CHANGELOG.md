# 変更履歴

本プラグイン（`claude-harness`）の利用者向け変更履歴。**破壊的変更と、それに対して利用者が取る操作**を記録する。

- 記録の開始は **4.0.0** から。3.x 以前は版数だけを上げていたため履歴が無く、経緯は git log と [`docs/adr/`](docs/adr/) を参照する。
- 版数は `plugin/.claude-plugin/plugin.json` の `version` が正本。破壊的変更があればメジャーを上げる。
- **設計判断そのものの正本は ADR** であり、本ファイルはそれを利用者の操作へ翻訳したもの。理由を知りたい場合は各項の ADR リンクを辿る。

---

## [Unreleased]

---

## 5.6.0（harness CLI: `runtime/v5.6.0`）

### 変更

- **品質ゲートの宣言で、ゲートごとに実行するディレクトリを指定できるようにした（Issue #436）。** モノレポや、検査の入口が下のディレクトリ（例: `web/` の npm）にあるリポジトリで、リポジトリを変えずに品質ゲートを回せるようにするため（`cd web && npm test` はシェル構文として拒否される）。`.claude-harness/quality-gate.json`（home の宣言を含む）のゲートの値に `{"cmd": "<コマンド>", "dir": "<ディレクトリ>"}` を、最上位に既定の `"dir"` を書ける（ゲートの `dir` が優先）。`dir` はリポジトリのルートからの相対パスで、`..`・絶対パス・`~`・実在しない・リンクでリポジトリの外へ出るものは `undeclared` で止まる。コマンドの約束（シェルを介さない・一覧に照らす）は変わらない。記録（`status --json` の `outputs.quality.gates`）のゲートごとに `dir` が増える。`quality-check-runner.sh`（`/quality-check`）にも `--lint-dir`・`--typecheck-dir`・`--test-dir` を足した。詳細は `runtime/README.md` の「品質ゲートのステップ」。**利用者が取る操作**: 何もしなくてよい（文字列だけの宣言は今までどおりルートで実行する）。

---

## 5.5.0（harness CLI: `runtime/v5.5.0`）

### 変更

- **品質ゲート・CI の運用・上げる前のゲートの宣言を、リポジトリに無ければ利用者の home（`~/.claude-harness/repos/<owner>/<repo>/`）から読むようにした（Issue #433）。** 自分以外のリポジトリで、ハーネスのための `.claude-harness/` をコミットせずに使えるようにするため。PR の宛先に宣言があればそちらが勝つ（今までの動きは変えない）。home から読んだときは記録の `declaration` に `source: home`・絶対パス・`sha256` が残り、宛先から読んだときは `source: base` が増えるだけ。run を始めるときに home の宣言の sha256 を run ディレクトリに控え、run の途中で変わったら読む段が止まる。置き場の根は環境変数 `HARNESS_HOME_DECLARATIONS_DIR` で差し替えられる。詳細は `runtime/README.md` の「宣言を利用者の home に置く」。**利用者が取る操作**: 何もしなくてよい（使うときは home に宣言を置く）。

---

## 5.4.1（harness CLI: `runtime/v5.4.1`）

### 修正

- **`worktree-setup` が、main だけを取る形のクローン（`git clone --single-branch` 等で、取得の設定 `remote.origin.fetch` が main だけ）でも、リモートにだけ在る base（統合ブランチなど）や既存ブランチから作業ツリーを作れるようにした（Issue #430）。** 今までは素の `git fetch origin <ブランチ>` で取っていたため、取得の設定がそのブランチを含まないと追跡 ref（`origin/<ブランチ>`）ができず、`git worktree add` が失敗していた。これからは取り込み先を明示した `git fetch origin +refs/heads/<b>:refs/remotes/origin/<b>` で取る。クローンの取得の設定は変えない。**利用者が取る操作**: 何もしなくてよい。回避のためにクローンの取得の設定へ足した refspec（`integration/*` 等）は、外しても動く。

---

## 5.4.0（harness CLI: `runtime/v5.4.0`）

### 変更

- **`/self-review` の修正の反復の上限を、引数 `--max-rounds <N>` で変えられるようにした（Issue #427）。** 今までは「最大 3 周」がスキルの文に固定で、`harness` の上書きが届かなかった。`ticket` のワークフローの `limits` に `self_review_rounds`（既定 3）を足し、`implement`・`fix`・`respond` の段が添付データの `harness.limits.self_review_rounds` を `/self-review` へ `--max-rounds` で渡す（`feature-implementer` もそのまま渡す）。0 なら修正をせず、初回のレビューと懐疑的検証の結果を報告する。添付データの `harness` に、run の `limits` の効いた値（`limits`）を足した。**利用者が取る操作**: 何もしなくてよい（既定は今までどおり 3 周）。周の数を変えるには、リポジトリの `.claude-harness/overrides/ticket.yaml` に `limits: { self_review_rounds: 1 }` のように書く。
- **受入基準を、利用者が観測できる振る舞いに限るようにした（Issue #425）。** 文書の内容（用語集の行・設計書の節に何が書いてあるか）を受入基準にすると、文書に決まった文字列があるかを読むだけの単体テストが基準ごとに作られていた。これからは、(1) `/define-feature` は文書の変更を受入基準にせず、機能仕様の「## やること」節（テンプレートに追加。該当が無ければ削る）に書く。`spec-critic` は文書の項目を指摘し、`spec-fixer` が「やること」へ移す。`/create-ticket` の分解は「やること」の項目を実装チケットへ写す。(2) `feature-implementer`・`/tdd-impl`・`/create-e2e` は、文書の内容を述べる基準が残っていても文字列を読むだけのテストを作らず、**要人間判定**として返す。コードの値と文書を照らして直し忘れを検出するテストは、これまでどおり書いてよい。(3) `/promote-verify` は、基準ごとに `criterionKind`（`behavior` | `document`）を受け取り、文書の項目を反証（`finding-verifier`）の対象にせず `needsHumanReview: true` にして、報告の「人が確かめる文書の項目」に列挙する。**文書の項目を持つ親Issueでは `readyForPromotion` が `false` になる**（判定式は変えていない。人の確かめが残っていることを示す）。**利用者が取る操作**: 何もしなくてよい。利用側のリポジトリに既にできた文字列を読むテストは自動では消さないので、各リポジトリで削る。
- **`/promote-verify` が、受入基準を検証しやすい単位のまとまりで 1 体のエージェントに渡すようになった（Issue #423）。** 今までは受入基準 1 件につき `doc-verifier` を 1 体、`consistent` と出た基準ごとに `finding-verifier` をもう 1 体起動していた（基準が 127 件なら最大で約 250 体）。これからは、1 まとまり（上限は既定 10 件。正本は `skills/promote-verify/SKILL.md` の `MAX_CRITERIA_PER_GROUP` の 1 行）を 1 体に渡し、1 体が基準ごとに判定・根拠・推奨を返す。反証（`finding-verifier`）も、`consistent` になった基準を同じまとまりのまま 1 体に渡す。まとまりは、(1) 子Issueの `対応する受入基準:` の行（子Issueごと。対応するマージ済みの PR の変更ファイルの一覧を添える） (2) 親Issueの受入基準の節の中の `### ` の小見出し (3) 並び順、の順に最初に使える手がかりで作り、上限を超えたら並び順のまま割る。小さいまとまりは、ほかのまとまりと混ぜない。まとまりの応答に入っていない基準・形が違う基準は、今までどおり `verification_failed`（反証では `uncertain`）として人の確認へ回す。報告に「まとまりの作り方」（まとまりの数と使った手がかり・複数の子Issueが挙げた基準・親Issueに無い ID）が増える。受入基準チェックリストの表の列と、`readyForPromotion` の判定式（`promotion-decision`）は変わらない。**利用者が取る操作**: 何もしなくてよい（プラグインを更新すれば効く）。
- `agents/doc-verifier.md`・`agents/finding-verifier.md` に、複数の対象をまとめて渡されたときは対象ごとに独立に判定して 1 件ずつ返すことを足した。`/self-review`・`/pr-merge` での `finding-verifier` の使い方（指摘ごとに 1 体）は変わらない。

### 追加

- **`extract-acceptance-criteria` の出力の `criteria` の各要素に、節 `section`（`"受入基準"` | `"完了条件"`）と小見出し `subheading`（節の中の `### ` 見出しの文。無ければ `null`）を足した（Issue #423）。** 既存の項目（`id`・`text`・`checked`）と通しIDの振り方は変わらない。
- **スクリプト `group-acceptance-criteria` を足した（Issue #423）。** 受入基準の一覧・子Issueごとの受け持ち・上限（`--max-per-group`。必須で既定値は無い）から、まとまりの一覧・複数の子Issueが挙げた基準・親Issueに無い ID を JSON で返す。仕様は `scripts/specs/group-acceptance-criteria.md`。`claude-harness-run group-acceptance-criteria` で呼べる（`scripts/` 直下の `*.sh` は追加の登録なしでランチャーの対象になる）。

---

## 5.3.0（harness CLI: `runtime/v5.3.0`）

### 追加

- **`harness run reflect` が、統合ブランチの名前を `artifact_ref` に受けられるようになった（Issue #413。#409 の S3b-3）。** `--input artifact_ref=integration/c-12` のように渡すと、統合ブランチから既定ブランチへの PR を探し（在れば使い、PR を増やさない）、無ければ題名と概要を LLM（新しい段 `describe`。読むだけ）が書き、`open`（`pull-request` の新しい `action: open`。決定的な Go の段）が PR を作る。本文の「入っているタスクの PR」の表と、`Closes`・`Refs` の行は、統合ブランチへ入ったタスクの PR の本文から（行の全体が `Closes #<番号>`・`Refs #<番号>` の形のものだけ）Go が写し、LLM の出力からは作らない。既定ブランチの最新はマージのコミットで統合ブランチへ push し、検証して、レビュー待ち（`options` は `land` だけ。`role` の付いた要素は出さない）で待つ。`land`（squash）で既定ブランチへ入れた後は、`retire`（`pull-request` の新しい `action: retire`）が統合ブランチを origin から消す。消すのは「PR が入っている・宛先・head のブランチ・入った先頭」を段の中で確かめ、origin の先頭が入った先頭と同じときだけ（`--force-with-lease=<参照>:<先頭>`）で、合わなければ消さずに `kept`（実行は `succeeded`・終わりの理由 `landed_integration_kept`）。取り消し・失敗では統合ブランチを消さず、作った PR も閉じない。PR の URL を渡した依頼は、動きが変わらない（入れた後に PR のブランチを消さない。`land` の後に `retire-route`〔`select`〕を 1 つ通るだけ）。段は 12 → 17。`adopt` の出力に `source`（`pr`・`integration`）を、`outcome` に `no_pr`・`branch_missing`・`empty` を足した。接続契約の版（1）・ワークフローのスキーマ版（`harness.workflow/v1`）は変えない。`plugin/` のスクリプトは変えない。**利用者が取る操作**: 5.2.0 で始めて、レビュー待ちのまま残っている `reflect` の run は、組み込みの `adopt` の出力に足した結果（`no_pr`・`branch_missing`・`empty`）を開始時の定義が扱わないため、新しい CLI では再開できない（版の不一致として止まる）。5.2.0 の CLI で終えるか、`harness cancel` して新しい CLI で依頼し直す。
- **上書きで外せない守りに、規則 8 を足した（docs/harness-runtime-overrides.md §6.2）。** origin のブランチを作る・消す・PR を作る段（`pull-request` の `action: ensure-base`・`open`・`retire`）のキーと、そこへ入る・そこから出る遷移は上書きで変えられず、`overridable.skips` にも `overridable.routes` にも挙げられない。origin のブランチを消す操作は `retire` の段の中にしか無い。**利用者が取る操作**: 何もしなくてよい（同梱の定義は、この規則に当たる宣言を持たない）。
- **統合ブランチ宛ての `land`・取り込みが、入れた後の統合ブランチの先頭を記録するようになった（Issue #412。#409 の S3b-2）。** 宛先が `Workspace.integration_branch` と同じ `sync`・`land-sync`・`land` は、`workspace` イベント（`action: integration`）で統合ブランチの先頭を書く。取り込みで fetch した宛先は fetch した `origin/<統合ブランチ>` の先頭、`land` が入れたとき（`landed`）は入れた後のコミット（`merge_commit` と同じ値）。入れて終えた実行では、`harness contract` の `role: integration` の `commit` が入れた後のコミットになる（`role` の無い `commit` と同じ値で、いつもちょうど 1 つの決まりは変わらない）。`ready` の後の道（`merge`・`human-merge`）で終えた実行は変わらない。
- **`harness status`・`harness contract status` が、`refresh: pr-head` のゲートで待っている間に、統合ブランチの先頭も読み直すようになった。** 統合先の記録のある実行だけ、PR の先頭の前に `git ls-remote origin refs/heads/<統合ブランチ>` を呼び、記録と違えば `integration` を書く（読めなければ書かず、標準エラーに理由を出して記録のまま出す）。統合先の記録の無い実行は `ls-remote` を呼ばない。文法・接続契約の版（1）・スキーマ版（`harness.workflow/v1`）は変わらない。**利用者が取る操作**: 何もしなくてよい。
- **`harness run ticket` が、統合先（統合ブランチ）を決めて作れるようになった（Issue #411。#409 の S3b-1）。** `uses_integration=true` と `challenge_id` を渡すと、PR の宛先は統合ブランチ `integration/<challenge_id を小文字にしたもの>`（例: `C-12` → `integration/c-12`）になり、origin に無ければ既定ブランチの先頭から作る（在れば動かさない）。`resolve` の後に、段 `integration-route`（`select`）と `integration`（`pull-request` の新しい `action: ensure-base`）を足した（段は 27 → 29）。`uses_integration` を渡さない実行は、段が 1 つ（`integration-route`。外部を呼ばない）増えるだけで、動き・出力・失敗の理由は変わらない。`Base:` 行・`base` の入力で人が作った統合ブランチを渡す今までの道も変わらない（無ければ `base_missing`）。
- **`harness contract` の `artifacts` の要素に、任意のキー `role` を足した。** 統合先を使う実行だけが、統合ブランチ（`kind: branch`）とその先頭（`kind: commit`）を `role: integration` の要素で 1 つずつ出す。`role` の無い要素（PR・作業ブランチ・`commit`）の意味と数は変えない（`role` の無い `commit` はいつもちょうど 1 つ。PR を出す前は 0）。
- `Workspace` に `integration_branch`・`integration_head` を、`workspace` イベントに `action: integration` を足した（任意の欄。古い記録には無い）。

### 変更

- **`land` が squash で入れるとき、出来るコミットの題名を「PR の題名 (#番号)」にするようになった（Issue #417）。** `gh pr merge` に `--subject "<PR の題名> (#<番号>)"` を付ける。今までは、コミットが 1 つだけの PR では GitHub の既定でそのコミットの文面が題名になっていた（複数なら PR の題名）。統合ブランチ宛て（`ticket`）・既定ブランチ宛て（`ticket`・`reflect`）のどちらにも効く。`--match-head-commit` と、通した中身（`approved_ref`）の確かめ・squash で入れること・`--auto`・`--admin`・`--delete-branch` を付けないことは変えない。接続契約の版（1）・スキーマ版（`harness.workflow/v1`）・flywheel との契約の形は変えない。**利用者が取る操作**: 何もしなくてよい。
- **5.2.0 の CLI で始めてレビュー待ちのまま残っている `reflect` の実行は、新しい CLI では再開できない。** 組み込みの `adopt` の出力に足した結果（`no_pr`・`branch_missing`・`empty`）を、開始時の定義が扱わないため、版の不一致として止まる。**利用者が取る操作**: 5.2.0 の CLI で終えるか、`harness cancel` して新しい CLI で依頼し直す。
- **`reflect` の失敗の理由 `integration_reflect_unsupported` を外し、`artifact_ref_invalid`（PR の URL でも受けられるブランチの名前でもない・既定ブランチの名前）に置き換えた。** 足した理由: `integration_missing`（受けた名前のブランチが origin に無い）・`integration_empty`（既定ブランチに無いコミットが 1 つも無い）・`describe_failed`（題名と概要を書けなかった）・`pr_not_found`（PR を作ったのに見つからない）。終わりの理由（成功）に `landed_integration_kept`（既定ブランチへ入れたが、統合ブランチを残した）を足した。flywheel は失敗の理由の語で分岐しない。ブランチの名前の形の `artifact_ref`（例: `7`）は、これまで `unsupported_ref` で止まっていたが、ブランチの名前として扱われ、origin に無ければ `integration_missing` で止まる。
- **失敗の理由 `integration_unsupported` を外し、`integration_create_failed`（origin が統合ブランチを作ることを拒んだ）を足した。** `uses_integration=true` が `integration_unsupported` で止まることはなくなった。`uses_integration=true` で `challenge_id` が無い・形が違う・`base` も渡された場合は `input_invalid` で止まる。ワークフローの定義の文法では、`action` の値にハイフン（`ensure-base`）を書けるようにした。接続契約の版（1）・ワークフローのスキーマ版（`harness.workflow/v1`）は変えない。

---

## 5.2.0（harness CLI: `runtime/v5.2.0`）

### 追加

- **`harness run ticket` が、Issue を持たないタスクも始められるようになった（#388 の S3-1。Issue #391）。** 新しい入力: `task_file`（タスクの文面のファイルの絶対パス。あれば作業の範囲の正本になり、`analyze`・`implement` はそのファイルを読む）・`task_id`（`T-<番号>`）・`uses_integration`（`true` は `integration_unsupported` で止まる。統合先を作る道はまだ無い）・`challenge_id`（受けるだけで使わない）。`issue` は必須でなくなった（`issue` も `task_file` も無い・`issue` も `task_id` も無いなど、入力の組み合わせの誤りは `resolve` が `input_invalid` で止める）。作業ツリーの場所とブランチの名前は名前の鍵で決まる: `task_id` があれば `<root>/task-<n>`・`{type}/task-<n>-{説明}`、無ければ今までどおり `<root>/issue-<n>`・`{type}/issue-<n>-{説明}`（同じ Issue のタスクが `task_id` を変えて同時に走っても重ならない）。`resolve` の出力に `key`・`task_file`・`scope` を足し、`outcome` に `input_invalid`・`integration_unsupported` を足した（`ticket` の失敗の理由も同じ 2 つが増える）。`plugin/scripts/worktree-setup.sh` の第 1 引数は、Issue の番号（数字だけ。出力も動きも今までと同じ）に加えて鍵（`issue-<n>`・`task-<n>`・`pr-<n>`）を受け、出力の JSON に `key` を足した（`issue` は鍵が `issue-<n>` のときだけ数、ほかは `null`）。`workspace` の `acquire` の `with` に `key` を足し、`issue` を任意にした。作業ツリーの外にある `task_file` を LLM の段が読めるよう、`llm` の段に任意のキー `add_dirs`（文字列の参照かリテラルの列）を足し、空でない値を `claude` の `--add-dir` へ渡す（`resolve` の出力に `task_dir` を足し、`analyze`・`implement`・`e2e` が使う）。**利用者が取る操作**: `issue` だけで始める呼び出しは何も変えなくてよい。新しい入力を使うには、harness CLI を更新する（定義と指示文は harness CLI に埋め込まれている）。
- **ゲートの解決に、通した中身の識別を添えられるようになった（Issue #392。#388 の S3-2）。** `harness resume`・`harness contract resume` に任意のフラグ `--approved-ref SHA` を足した（`approve` には無く、渡すと使い方の誤り）。値は `gate_resolved` の `approved_ref`（空なら出さない。`status --json` のゲートの履歴に出る）に残り、ワークフローの input 型のゲートから出る `goto` の `with` で `$gate.approved_ref` として次の段へ渡せる（添えなければ空の文字列。`--note` は求めない）。あわせて、ゲートへの遷移（`{ gate: <id> }`）に任意の `detail`（参照 1 つ）を足した。開いたゲートの `status --json` の `waiting[].detail`・契約の `requested_action.text`（先頭の文の後ろ）・`summary`（末尾）に戻った理由が出る。`goto` には任意の `interrupted: { fail: <理由> }` を足した。この遷移で始まるラウンドは、runner が居なくなったときに `interrupted` ゲートで待たず、その理由で失敗で終わる（`$gate.approved_ref` を渡す遷移は書かなければ読み込みで拒否する）。契約の版（1）とワークフローのスキーマ版（`harness.workflow/v1`）は変わらず、これらを使わない run の動きも変わらない。**利用者が取る操作**: 何もしなくてよい。同梱の `ticket` はまだこれらを使わない（使う定義は次の変更で入る）。
- **`harness run ticket` が、宛先の最新を取り込み、通した中身と一致したときだけ宛先へ入れられるようになった（Issue #393。#388 の S3-3）。** `pull-request` の種類に `action`（書かなければ `publish`＝今までの動き）を足し、`sync`（宛先の最新をマージのコミットで取り込む。rebase・強制 push はしない）・`push`（強制しない push で PR の先頭を更新する）・`land`（PR の先頭が通した中身と一致し、宛先の最新を含むときだけ、`gh pr merge --squash --match-head-commit` で入れる）を使えるようにした。同梱の `ticket` は、(1) **コミットのたび（最初のレビュー待ちの前と、差し戻しの修正の後。`commit` の後・`e2e-route` の前）**に宛先の最新を取り込む（`respond` の後には挟まない。衝突は新しい指示文 `sync-resolve.md` の LLM の段が直し、取り込みのコミットの形を機械が確かめる。回数は `limits.sync_resolve`＝3）。(2) レビュー待ち（`review`）が `land` を受け付ける（`options` が `["respond","ready","land"]` になる）。`harness resume`・`harness contract resume` に `--input land --approved-ref <先頭のコミット>` を渡すと、一致して宛先の最新を含むときだけ入れて片付けて `succeeded`（理由 `merged`）で終わる。宛先が動いていれば入れずに取り込んで push し、新しい先頭でレビュー待ちへ戻る。通した中身と違う・チェックが通っていない・PR を読めない等も、入れずに理由（`detail`）を添えてレビュー待ちへ戻る。入れ終えるかレビュー待ちへ戻るまで他の待ちへ移らず、その間に runner が落ちた run は失敗の理由 `interrupted_after_land` で終わる（`resume` は終わりの状態を返し、2 度入れない）。成果物の `commit` は、PR のいまの先頭（入れて終わった run では入れた後のコミット）を 1 つだけ出す。失敗の理由に `sync_conflict`（衝突を直せなかった）・`sync_not_merge_only`（衝突を直す段が、取り込みのコミットの外に変更を足した）・`branch_diverged`（手元の作業ブランチと origin が枝分かれしている。rebase も強制 push もしない）・`local_head_mismatch`・`remote_unavailable`（最初のレビュー待ちの前の取り込みで、fetch が origin へ届かない）・`push_rejected`・`push_failed`・`merge_not_confirmed`・`pr_base_changed`・`merged_unapproved`・`interrupted_after_land` が増えた。最初のレビュー待ちの前の取り込みは、Issue だけで始めた run にも入る（決定済み）。ワークフローの上書きでは、`land` の段（種類と `action` で決める）・そこから出る遷移・通した中身を渡す遷移を付け替えられず、`overridable.skips` にも挙げられない（`docs/harness-runtime-overrides.md` §6.2 の規則 7）。契約の版（1）とワークフローのスキーマ版（`harness.workflow/v1`）は変わらない。**利用者が取る操作**: 何もしなくてよい（`ready` の後の道〔`merge-route`・`merge`・`human-merge`〕は変わらない）。harness CLI を更新する（定義は CLI に埋め込まれている）。取り込みが入るので、`ticket` の run の PR にはマージのコミットが増えることがあり、`commit` と `quality` の間に `sync` の段が増える。上の新しい失敗の理由で止まったときは、`/impl` の「失敗の主な理由」に沿って、衝突・枝分かれ・origin への到達を人が直してから新しい run で再実行する。
- **`harness contract` の出力に、任意のキー `facts` を足した（Issue #394。#388 の S3-4）。** 名前 → 値（どちらも文字列）で、値が 1 つも無ければキーごと出さない。ワークフローの定義が最上位の `facts: { <名前>: [$steps.<段>.<欄>, ...] }` で宣言し、値は並べた段のうち最後に成功して終わり、その欄を返した段のもの（欄を返さなかった段は値を変えない）。欄は、その段の出力スキーマにある文字列であること（読み込みで検査する）。上書き（override）には書けない。契約の版は 1 のまま（いまあるキーと値の意味は変えない。知らない側は読み飛ばす）。同梱の `ticket` は `facts.self_review` を宣言し、レビュー待ちの出力に毎回出る。`ticket` の `fix`・`respond` の出力に、必須の欄 `self_review`（`complete`・`incomplete`・`not_run`。欄の無い出力は型付きの出力の検査で拒まれる）を足し、**`fix`・`respond` が `/self-review` を実行する**ようにした（`/impl` の利用者から見た変化: レビュー対応・差し戻しの修正の段が、直した分への自己レビューの分だけ長くなる）。この段で `/self-review` を実行していなければ、中身を変えていないときも `not_run` を返す（`implement` が `complete` の後に `respond` が `not_run` を返せば、`facts.self_review` は `not_run`。「欄を返さなかった段は値を変えない」は `facts` の一般の決まりとして残る）。`respond` は、添え書きが「自己レビューの実行」だけを求めていて直すものが無いときは `no_change` を返してよい。`/pr-review-respond` のスキルは変えていない。`respond` はこの段でコミットを足したら（`/pr-review-respond` の修正でも `/self-review` の指摘の修正でも）**返す前に自分で作業ブランチへ通常の push（強制しない）をして**必ず `pushed` を返し、`needs_human` では `/self-review` の指摘を直すコミットを足さない（`respond` の push を後ろの `publish` に任せる形は動きの変更だったので、#403 で元に戻した。品質ゲートを省く上書き `respond.pushed: ci` でも、レビュー対応のコミットは PR に載る）。これらは指示文の決まりで、機械で固定するのは、欄が必須であることと、後の段の `not_run` が値を置き換えることだけ。`fix`・`respond` の `self_review` が `complete` でなくても harness は止めない。**利用者が取る操作**: 何もしなくてよい。この版より前に始めた run には宣言の写しが無く、`facts` は出ない。設計は [`docs/harness-runtime-design.md`](docs/harness-runtime-design.md) §5.6.2「`facts`」。
- **レビュー待ちの間に外から push されても、`harness status`・`harness contract status` が PR の先頭を取り直すようになった（Issue #395。#388 の S3-5）。** ゲートの任意のキー `refresh: pr-head`（`type: input` のゲートにだけ書ける。同梱の `ticket` では `review`）を足した。この印のあるゲートで待っている unit について、`gh pr view <n> --json headRefOid` で先頭を読み、記録と違えば `workspace` イベント（`action: head`）を足してから出力する。契約の `commit` は取り直した先頭になる。`gh` が読めないときは何も書かず、標準エラーに理由を出して、記録のまま出力する。印の無いゲートでは `gh` を呼ばない。`gate_opened` に `refresh`（空なら出さない）が増える。スキーマ版は `harness.workflow/v1` のまま。この版より前に始めた run は開始時の定義（印が無い）で続くので、`gh` を呼ばない。**利用者が取る操作**: 何もしなくてよい（harness CLI を更新すれば効く。定義は CLI に埋め込まれている）。

- **`harness run reflect` を足した（Issue #396。#388 の S3-6）。** すでにある PR（`--input artifact_ref=<PR の URL>`）を、既定ブランチの最新をマージのコミットで取り込んで検証し、レビュー待ち（`options` は `land` だけ）で `land`（`--approved-ref` に通した先頭のコミット）を受けたときだけ、既定ブランチへ入れる（入れ方・確かめは `ticket` の `land` と同じ）。ブランチの名前の入力は `integration_reflect_unsupported` で止まる（統合ブランチを上げる道はまだ無い）。扱えない PR（開いていない・宛先が既定ブランチでない・フォークから・下書き・別のリポジトリ）は、作業ツリーを作らず `pr_not_open`・`pr_not_default_base`・`pr_from_fork`・`pr_draft`・`pr_other_repo` で失敗する。そのための部品: `pull-request` の `action: adopt`（`with.ref`）・`workspace` の `acquire` の `with.mode: detached`（ブランチを checkout しない形で作る。PR のブランチが別の作業ツリーで checkout されたままでも進める）・`plugin/scripts/worktree-setup.sh --detach <鍵> <ブランチ> <base>`（出力に `"detached": true` を足す。付けないときの出力・動きは変えない）・最上位の `release_on`（`[cancelled, failed]` から選ぶ。`succeeded` は書けず、上書きでも書けない）。**`release_on` を書いた定義は、取り消し・失敗で終わるとき、終わりを書く前に、その run が作った作業ツリーを `worktree-cleanup.sh --force` で消す**（`workspace` イベントの `released`。消せなくても終わりは成立させる）。`ticket` は `release_on` を書かないので、取り消し・失敗のときに作業ツリーを残すいまの動きは変わらない。契約の版・ワークフローのスキーマ版は変えない（`harness.workflow/v1`）。**`plugin/scripts/worktree-setup.sh` を変えたので、プラグインを更新するまで古い `worktree-setup.sh` には `--detach` が無い**が、CLI は埋め込んだ側のスクリプトを使うので、新しい CLI は古いプラグインのままでも動く。

### 変更

- **#388 の区切り全体のレビューの指摘を直した（Issue #403）。** 安全の決まり（宛先へ入れるのは `land` の段の中だけ・通した中身と PR の先頭が一致したときだけ・rebase と強制 push をしない）は変えない。契約の版（1）・出力のキーと値の集合・レビュー待ちへの 2 つの答え（`respond`・`ready`）の意味も変えない。(1) `respond` が自分で作業ブランチへ通常の push をする（上の S3-4 の項）。(2) `fix`・`respond` の `self_review` が必須の欄になる（同）。(3) `reflect` の最初の取り込みが、手元の先頭が受けた PR の先頭と同じことを確かめる（違えば push せず `local_head_mismatch` で失敗）。(4) `task_file` を渡した run の LLM の段へ渡すフォルダは、文面の写しだけが在る、この run だけのディレクトリになる（元の親ディレクトリ〔`/tmp` や `/`〕は渡さない。`resolve` の出力の `task_file` は写しのパス。置き場は OS の一時ディレクトリではなく run ディレクトリの下の `task/` で、レビュー待ちの間も run の後も残る。写した後に元のファイルが変わっても run は写しを読む。`command` の段は run ディレクトリの絶対パスを環境変数 `HARNESS_RUN_DIR` で受け取る）。(5) 失敗で終わる道（`interrupted` のゲートの `abort` など）でも、`release_on` の片付けが効く（片付けるものがあるかを判定できなかったときは、理由を警告に出す）。(6) 取り込みは、確かめた `refs/remotes/origin/<base>` の SHA を取り込む（同名のタグ・ブランチがあっても）。(7) `reflect` の `adopt` は、PR のホストも比べ、違えば `other_repo` で止める。(8) 契約の `requested_action.text` は、選択肢に `land` があるとき、`land` には `--approved-ref <通した先頭のコミット>` が要り、承認を持つ呼び出し元だけが使うことを出す。`/impl`・`/para-impl`・`ticket-worker` は、レビュー待ちへ `land` を投入しない。**利用者が取る操作**: 何もしなくてよい。`respond.pushed: ci` の上書きを使うリポジトリは、レビュー対応のコミットが PR に載るようになる。
- **値が空の文字列の入力（`harness run --input NAME=`、`harness contract start --input NAME=`）は、型に関わらず「入力が無い」と読むようになった。** 今までは `issue=` が型の誤りになり、`base=` は「指定あり」として `base_missing` になっていた。空の入力は `run_started.inputs` に記録しない。同じ名前を 2 度渡す誤りは、空でも数える。宣言の無い入力は今までどおり誤り。

---

## 5.1.0（harness CLI: `runtime/v5.1.0`）

### 追加

- **`harness run ticket` のレビュー待ち（`review`）と人の判断待ち（`review-human`）を `respond` で再開すると、添え書き（`--note`）がレビュー対応の段（`respond`）に届くようになった（Issue #377）。** 直す前は段に PR の番号しか渡らず、PR にレビューコメントが無いと添え書きを読まずに `no_change` で `review` へ戻っていた。今は段の入力 `note` に添え書きが入り、空でなければ PR のレビューコメントと同じく対応すべき指摘として扱う（PR にコメントが無くても `no_change` にしない。直さないと判断したら `needs_human` で人へ上げる）。対応したら、添え書きの要旨とどう対応したかを自分の PR に 1 件コメントする（本文のファイルは作業ツリーの外の一時ディレクトリに作り、打ち切られた段のやり直しでは既にあるコメントを重ねて付けない）。添え書きの無い再開は今までどおり拒否されず、`note` は空文字で、PR のコメントだけを読む。あわせて、ワークフローの遷移（`goto`）に、添え書きを任意にする欄 `note: optional` を足した（`$gate.note` を `with` で渡す遷移にだけ書ける。値は `optional` だけで、ほかの値は読み込みのエラー）。欄を書かない遷移（`design-deviation` の `follow-decision` など）は今までどおり `--note` を必須にする（設計 §3.3）。**利用者が取る操作**: このプラグインの版と harness CLI を合わせて更新する（`ticket` の定義と指示文は harness CLI に埋め込まれている）。呼び出し元は差し戻しの理由を `harness resume`・`harness contract resume`・`harness approve` の `--note` で渡せばよく、同じ文を PR に手でコメントしてから再開する回避策は要らなくなる。

### 変更

- **`harness run ticket` の実装の段で、`/self-review` が変更の種類に関わらず必須になった（Issue #381）。** テストだけ・文書だけの変更や小さな変更でも省けない。実装の段（`implement`）の出力に必須の欄 `self_review`（`complete` | `incomplete` | `not_run`。`/self-review` を実行したかと、その結果）を足した。`self_review` が `complete` でない出力は、`outcome` が `pass`・`skip` でもコミット・PR へ進まず、新しい段 `self-review-route` から実装の段へ 1 回だけ戻される（戻された実装の段は、作業ツリーの変更に対して `/self-review` を実行してから出力し直す）。2 回目も `complete` でなければ、PR を作らずに既存の `self_review_incomplete` で止まる。戻す回数の上限は `limits.self_review`（既定 1。上書きで変えられる）。あわせて、実装の段の指示文に、Issue の本文が求めた確認（例: 処理を外すとテストが落ちること）の結果を `summary` に、できなかった確認を理由とともに `unverified` に書くことを足した。`outcome` の値と意味は変わらない（`skip` は「`/self-review` を省いた」ことには使わず、`self_review: not_run` で表す）。**利用者が取る操作**: このプラグインの版と harness CLI を合わせて更新する（`ticket` の定義・型・指示文は harness CLI に埋め込まれている）。`status --json` の `units[].outputs.implement` を読む呼び出し元は、新しい欄 `self_review` が増えたことと、`implement` の後に `self-review-route` の段が入る（実装の段が 2 回走ることがある）ことに備える。`self_review_incomplete` で止まった run は、レビュアーと合流できなかった場合に加えて、`/self-review` を 2 回続けて実行しなかった場合も含む。

### 追加

- **接続契約 v1 の `requested_action` に、後方互換の任意項目 `options`（文字列の配列）を足した（Issue #384）。** 選択肢を持つゲート（回答待ち・レビュー待ち・端末が要る承認）で止まった run の `harness contract status`・`start`・`resume` は、そのゲートが受け付ける選択肢をゲートの定義の順に出す（例: レビュー待ちは `["respond","ready"]`、設計とのずれのゲートは `["follow-decision","abort"]`）。値は `--input` の照合と `text` の「choices: …」に使う一覧と同じで、そのまま `--input` に渡せる。選択肢の無い待ち（観測のゲート）と `requested_action` が `null` の出力では、キーごと出さない。`--accept-kind review` で `kind` が `review` になっても値は同じ。`text` の「choices: …」は互換のため残す。契約の版は 1 のまま。**利用者が取る操作**: 何もしなくてよい。呼び出し元は、選択肢を `text` から読む代わりにこの項目を読める（flywheel 側の扱いは masanami/flywheel#592）。

---

## 5.0.5（harness CLI: `runtime/v5.0.5`）

### 追加

- **接続契約 v1 の `requested_action` に、後方互換の任意項目 `resolvable_by` を足した（Issue #378）。** 端末が要るゲート（`requires_tty`。例: 設計とのずれのゲート）で止まった run の `harness contract status` は、`requested_action` に `"resolvable_by": "terminal"` を出す。このゲートは `contract resume` では解けず、人が端末で `harness approve` を打つ必要があることを、呼び出し元が `text` を読まずに判別できる。resume で答えを返せば解けるゲート（回答待ち・レビュー待ち・観測）の出力は変わらず、この項目は出ない。契約の版は 1 のまま。**利用者が取る操作**: 何もしなくてよい。呼び出し元は、項目が無いときを今までどおり「答えで解ける」として扱えばよい（flywheel 側の扱いは masanami/flywheel#631）。

---

## 5.0.4（harness CLI: `runtime/v5.0.4`）

### 追加

- **接続契約 v1 の `requested_action.kind` に、レビュー待ちを表す `review` を足した（Issue #372）。** ワークフローの `gate` ステップに任意のキー `contract_kind: review`（書けるのは `review` だけで、`input` 型・`decider: parent | any` のゲートに限る。ほかの値・ほかのゲートは読み込みのエラー）を書くと、`harness contract status|resume --accept-kind review` で受け付けを宣言した呼び出しにだけ、そのゲートの待ちを `kind: review`（`decider: parent`。`text` と解決の仕方 `harness contract resume <run> --unit <u> --input <respond|ready>` は `answer` と同じ）で出す。組み込みの `ticket` ワークフローの `review` ゲートに書いた。`status --json` の `waiting[]` に `contract_kind` が出る（書かれたゲートだけ）。宣言の無い呼び出しの出力は変わらない。**利用者が取る操作**: 何もしなくてよい（宣言しない限り今の出力のまま）。`review` を受け取りたい呼び出し元は、`review` を受け付けられるようにしてから、`contract status`・`contract resume` に `--accept-kind review` を足す（設計 §5.6.1）。

### 修正

- **`--accept-kind review` を宣言した呼び出しで、複数の unit がゲートで待つときに `requested_action` として選ぶ順を `approve` → `answer` → `review` → `observe` に直した（Issue #374）。** 直す前は `answer` → `review` → `approve` → `observe` で、宣言すると人の承認（`approve`）より回答待ち（`answer`）が先に選ばれていた。宣言の無い呼び出しの順（`approve` → `answer` → `observe`）は変わらない。**利用者が取る操作**: 何もしなくてよい（現行のワークフローの unit は 1 つなので、この順が効く場面は起きない）。

---

## 5.0.3（harness CLI: `runtime/v5.0.3`）

### 追加

- **CI の運用の宣言 `.claude-harness/ci.json`（`{"trigger": "per-push" | "after-merge"}`）で、CI を「既定ブランチへのマージの後だけ」走らせる運用をリポジトリごとに選べるようになった（Issue #363）。** 宣言は品質ゲートの宣言と同じく PR の宛先（`origin/<base>`）から読む。`after-merge`（PR では CI が走らず、既定ブランチへのマージの後だけ走る）のとき、`harness run ticket` の `ci` の段は CI を待たずに（約 2 分の「CI 無し」の確定もせずに）新しい結果 `ci: skipped`（`none` とは別の値）で `review` へ進む。宣言が無い・`per-push` のときは今までと同じ。壊れた宣言・知らない値は警告を出して `per-push` として扱う。`/pr-merge` は宣言を読まず、どの宛先でも今までどおり即時マージする。新しいスクリプト `plugin/scripts/ci-trigger.sh`（宣言の読み手）。**利用者が取る操作**: 使わないなら何もしない。使うなら、CI のワークフローの起動を既定ブランチへの push（と必要なら `workflow_dispatch`）だけにし、既定ブランチの保護の必須チェックを外し（残すと PR がマージできない）、宣言を既定ブランチ（統合ブランチ方式なら統合ブランチにも）へ入れる。Linux 固有の不具合と他の PR と合わさった状態の不具合はマージの後の CI で見つかる（手順は `runtime/README.md` の「CI の運用の宣言」）。`status --json` の `units[].outputs.ci.ci` を読む呼び出し元は、新しい値 `skipped` を `green`・`none` と同じく先へ進んだものとして扱う。このプラグインの版と harness CLI を合わせて更新する（`ci` の段の定義とスクリプトは harness CLI に埋め込まれている）。

### 変更

- **`harness status` が案内する再開のコマンド（`status --json` の `waiting[].resume_command`、テキスト表示と `harness graph --run` の `resume:` 行）は、`resume` の形が `harness resume --detach <run-id> --unit …` になった（Issue #359 の追補）。** `observe` 型のゲート（`human-merge` 等）と、`review`・`ci-pending`・`interrupted` などの既定の形が対象。案内をそのまま実行しても、ゲートを解いた後の進行が呼び出し元の時間の上限・シグナルから切り離される。人が端末で打つ `approve` の形（`requires_tty: true`）は同期のまま変わらない。`harness resume` の既定（フラグなし）の動きも変わらない。**利用者が取る操作**: 古い harness CLI は `--detach` を知らず、案内のコマンドが終了コード 2 で止まるので、このプラグインの版と harness CLI を合わせて更新する。案内の文字列を照合していた呼び出し元は `--detach` 付きの形に合わせる。

---

## 5.0.2（harness CLI: `runtime/v5.0.2`）

### 変更

- **`harness contract resume` は常にすぐ戻るようになった（Issue #359）。** ゲートの解決（入力の検証・解決の記録）はその場で行い、拒否は従来どおり run の状態のまま理由を `summary` に添えて返す。解いた後の run の進行は、`contract start` と同じく新しいセッションへ切り離したプロセスに渡し、その時点の状態（多くは `state: running`・`requested_action: null`）の契約 v1 の JSON を返す。続き（次のゲートでの待機・終わり）は `harness contract status <run-id>` で読む。契約の版は v1 のまま。**利用者が取る操作**: `contract resume` の JSON の `state` が次のゲートの `waiting` や終端になるのを前提にしていた呼び出し元は、`contract status` で読み直す。
- **`/impl` の再開の案内（`respond`・`ready`・`recheck` などの `harness resume`）は `--detach` 付きになり、再開の後は `harness status` で合流する手順を書いた（Issue #359）。** 前面の `harness resume` が Bash の上限で止められ、レビュー対応の途中で run が取り消される（`cancelled.actor=signal`）ことを防ぐ。**利用者が取る操作**: このプラグインの版と、`resume --detach` を持つ harness CLI を合わせて更新する（古い CLI は `--detach` を知らず、終了コード 2 で止まる）。

### 追加

- **`harness resume --detach`・`harness approve --detach`（Issue #359）。** 付けたときだけ、ゲートを解いた後の run の進行を `run --detach` と同じ切り離したプロセス（`runner.log`・`runner.lock`）に渡し、その時点の状態の JSON を出して終了コード 0 ですぐ戻る。ゲートの解決と拒否は呼び出したプロセスで同期に行う。解決で run がゲートか終端に着いたときは切り離さず、従来どおりの状態と終了コードを返す。付けなければ従来どおり同期。

---

## 5.0.1（harness CLI: `runtime/v5.0.1`）

### 変更

- **`harness contract start` は常にすぐ戻るようになった（Issue #347）。** run を始めた後、run を進めるプロセスを新しいセッションへ切り離して起動し、run の終わりやゲートを待たずに、その時点の状態（多くは `state: running`・`requested_action: null`）の契約 v1 の JSON を返す。進み具合・ゲートでの待機・終わりは `harness contract status <run-id>` で読む。契約の版は v1 のまま（キーと値の集合は変えていない）。**利用者が取る操作**: `contract start` の JSON の `state` が `waiting` や終端になるのを前提にしていた呼び出し元は、`contract status` で読み直す。
- **`/impl` は `harness run --detach` で run を始め、`harness status` で合流するようになった（Issue #347）。** run は呼び出し元の Bash の寿命と待ち時間の上限から切り離されて進むので、Bash の上限で run が取り消される（`cancelled.actor=signal`）ことは無くなった。#346 の `run_in_background: true`・`timeout: 7200000` の指示は外した。**利用者が取る操作**: このプラグインの版と、`--detach` を持つ harness CLI を合わせて更新する（古い CLI は `--detach` を知らず、`/impl` は終了コード 2 で止まる）。
- **runner がステップとステップの間で落ちた run も、`interrupted` ゲートで待つようになった（Issue #347）。** これまでは `running`・`runner_alive: false` のまま残り、`harness resume <run>`（入力なし）で続けられた。今後は次の `status`／`resume` で組み込みの `interrupted` ゲートへ送られ、`harness resume <run> --input rerun`（契約では `harness contract resume <run> --input rerun`）で次のステップから続ける。やめるなら `--input abort`。**利用者が取る操作**: 入力なしの `resume` で続けていた手順は `--input rerun` を付ける。

- **`ticket` ワークフロー（`/impl`）のレビュー対応（`respond`）が push した後、品質ゲート（`quality`）を通ってから CI の確認（`ci`）へ進むようにした（`respond → quality → publish → ci`。Issue #339・PR #342）。** これまでは push の後に直接 `ci` へ進んでいた。run の記録の SHA を PR の head とそろえるためで、`quality` が落ちれば `fix` へ差し戻し、E2E・CI と共有の上限を使う。
  - **移行が要るのは、上書き（`.claude-harness/overrides/ticket.yaml`）で `quality` を省いているリポジトリ。** 5.0.0 で案内した 2 行（`e2e-route.no`・`e2e.pass` を `publish` へ）に、`respond.pushed` を `ci` へ付け替える 3 行目を足す。完成形は次のとおり（`docs/harness-runtime-overrides.md` §5.2・`runtime/README.md`「品質ゲートのステップ」と同じ）。

    ```yaml
    # .claude-harness/overrides/ticket.yaml
    schema: harness.workflow-override/v1
    workflow: ticket
    steps:
      e2e-route: { on: { no: publish } }
      e2e: { on: { pass: publish } }
      respond: { on: { pushed: ci } }
    ```

  - **2 行のままだと**、上書きの検査は通るが、`respond` の push の後に `quality` が走る。品質ゲートの宣言（`.claude-harness/quality-gate.json`）が無ければ `quality_gate_undeclared` で止まる。黙って省かれて進むのではなく、目に見えて止まる。このとき `quality` は到達できるので、`status --json` の `skipped_steps` と `harness graph` の `skipped` には出ない。3 行そろえた後は、どちらにも `quality` が出ることで省けたと確かめられる。

### 追加

- **`harness run --detach`（Issue #347）。** 付けたときだけ、run を進めるプロセス（runner）を新しいセッションの子プロセスとして切り離して起動し、run ID を標準出力に 1 行出して終了コード 0 ですぐ戻る。付けなければ従来どおり同期。runner の出力は run ディレクトリの `runner.log`、同じ run の二重起動は `runner.lock` で防ぐ（`resume`・`approve` もこのロックを取る）。環境変数と作業ディレクトリは呼び出し元のものを引き継ぐ。run の記録に runner の開始時刻（`pid_start`）を残し、`status` は PID と開始時刻で runner の生存を確かめる（PID の再利用を見分ける）。

### 修正

- **run の状態のロックで、取られた直後のロックを別の書き手が「持ち主の居ないロック」と判定して奪い、2 者が同時にロックを持つことがあった競合を直した（PR #350）。** ロックの持ち主の記録を一時ファイルに書いてから置き換える形にし、持ち主の記録が空のロックは、作られてから十分に時間が経ったときだけ放棄とみなす。Linux で負荷の下で `harness resume`・`approve` と runner が重なったときに、イベントの記録の順序が崩れうる問題だった。

- **CI のチェックの取得（`gh pr checks`）に失敗したとき、「チェックが 0 件」と同じ扱いにしなくなった（Issue #343・PR #355）。** これまでは取得の失敗が続くと、CI の待ち（`ci-wait.sh`）が「CI 無し」（`ci: "none"`）と判定してレビューへ進み、マージ前の確認（`pr-merge-preflight.sh`）も「チェック無し」として扱っていた。今後は、CI の待ちは同じ待ち時間の枠の中で取り直し、取れないまま枠を使い切ると終了コード 1 で終わる。マージ前の確認は取得に失敗すると終了コード 1 で終わる。チェックが本当に 0 件のとき（gh が `no checks reported` を出すとき）の扱いは変わらない。**利用者が取る操作**: 無し（`ticket` ワークフローでは、取得の失敗が続くと「CI 無し」で進まずに run が失敗で止まる）。

---

## 5.0.0（harness CLI: `runtime/v5.0.0`）

### 破壊的変更

- **`/impl` を、散文の制御フローを持たず `harness` CLI の `ticket` ワークフローを呼ぶ薄いスキルにした（Issue #299・設計 `docs/harness-runtime-design.md` の段階 B〔PR-7〕）。** 実装フローの手順・分岐・差し戻しの上限は `runtime/workflows/ticket.yaml` が持つ。`/impl` は `harness run ... ticket` をバックグラウンドで起動し、run がゲートか終端に達するまで合流してから結果を返す。`harness` が見つからなければ止まり、散文の手順で代わりに進めることはしない。`/para-impl` と `ticket-worker` は散文のまま残る。以下は利用者に見える変更である。
  - **V1: 単一 Issue の `/impl`（と `/para-impl` に 1 件だけ渡した場合）も worktree で作業する。** これまでは作業ツリー（メインのチェックアウト）で `git checkout -b` していたが、`<リポジトリの 1 つ上>/<リポジトリ名>-worktrees/issue-<番号>` に作業ブランチが置かれ、メインのチェックアウトは触られない。手元で続きを編集するときは worktree へ移動する。
  - **V2: 単一経路でも、E2E の失敗による差し戻しが最大 3 回で打ち切られる**（これまで上限の記載が無かった）。CI の red による差し戻しも同じ上限を共有する。
  - **V3: CI が時間内に終わらなかったとき（または失敗ログの無い失敗で終わったとき）、失敗で終わらず `ci-pending` ゲートで止まる。** `harness resume <run> --input recheck` で CI の再確認から続けられる。
  - **V4: 単一経路でも `/explain-e2e` を自動では実施しない。** E2E 対象だった場合、`/impl` が次の操作として案内する。
  - **V6: 実装委譲の状態が `~/.local/state/claude-harness/`（`$XDG_STATE_HOME` があればその配下。`HARNESS_STATE_DIR` で変えられる）に残る。** 不要になった run のディレクトリは利用者が消す。
  - **V7: `harness` CLI の導入が要る。** CLI とプラグインの版が合わないと、`/impl` は CLI の終了コード 5 で止まり、どちらを更新すべきかを表示する。
  - **V8: 人間が決めるゲート（設計の逸脱・レビュー対応で人の判断が要る場合）は、端末から `harness approve` で解決する。** Claude に指示して解決させることはできない。
  - **`/impl` の返り方が変わった。** これまでは PR 作成と CI の確認で終わり、`/pr-review-respond`・`/pr-merge` を案内していた。今後は run の最初のゲートか終端で返る。人が直接使ったとき（`--worktree` なし）は、PR・CI の結果と run ID を報告し、レビュー対応は `harness resume <run> --input respond`、マージへ進めるのは `--input ready`（統合ブランチ宛は runtime がマージし、既定ブランチ宛は人がマージした後に `harness resume <run>`）、人の判断が要るゲートは端末からの `harness approve` を案内する。`/impl` は再開用の引数を持たない。
  - **`ticket-worker`（`/para-impl` の並列経路）から呼ばれたとき**（`--worktree` あり）、`/impl` は CI の確認の後の `review` ゲートで通常完了として返り、run は `review` で待ったまま残る（取り消さない）。`design-deviation` は判断待ち、`ci-pending`・その他のゲート・失敗（`quality_gate`・`ci_red`・`e2e`・`self_review_incomplete` 等）は `failure` として返る。CI の red の差し戻しは runtime の中で最大 3 回まで済ませており、返却にもそう書く。

- **`ticket` ワークフロー（`/impl`）が、PR を作る前に品質ゲートを機械で回すようになり、宣言の無いリポジトリでは PR を作らずに止まる（Issue #326）。** 品質ゲートのコマンドはリポジトリの `.claude-harness/quality-gate.json`（`{"lint": …, "typecheck": …, "test": …}`。値は `quality-check-runner` と同じく、シェルを介さない allowlist のコマンド）から、PR の宛先ブランチの版を読む。宣言が無い・形が違う・ゲートが 1 つも走らないときは `quality_gate_undeclared` で止まる。**利用者が取る操作**: 宣言を PR の宛先ブランチへ先に入れる（例: `{"test": "make check"}`）。pre-commit 等で同じゲートが既に回るなら、代わりにリポジトリの上書き `.claude-harness/overrides/ticket.yaml` で `quality` を省く（`steps: { e2e-route: { on: { no: publish } }, e2e: { on: { pass: publish } } }` の 2 行をそろえる。`runtime/README.md`「品質ゲートのステップ」）。落ちたゲートは `fix` へ差し戻され、E2E・CI と共有の上限 3 回を使い切ると `quality_gate_red` で止まる。あわせて `ticket` の `commit` ステップは `/commit`（safety net の `/quality-check`）を使わず、git で直接コミットするようにした。**既存の上書きの意味も変わる**: これまで `e2e-route: { on: { no: publish } }` は既定値を書き直すだけだったが、今後は E2E 不要の経路で `quality` を省くことを意味する（`e2e-route.no` の既定の行き先が `quality` になったため）。この行を書いている上書きは、品質ゲートを省くつもりが無ければ消す。

- **runtime が起動する `claude -p` は、利用者の対話での許可を受けられない。** 子プロセスは `HARNESS_CLAUDE_PERMISSION_MODE` のモード（`/impl` の既定は `auto`）と、利用者の settings の allow で動く。

### 追加

- **利用者が触れる面を試作で先に固めるスキル `/define-ux` を足した（Issue #330）。** 要件を文書にする前に、媒体（Web・CLI・API・バッチ・ゲームの画面の流れ）を推定して人に確かめ、場面の一覧を決めて `prototype/scenes.md` に書き（再開時はこれを読む）、媒体ごとの試作を `docs/features/<slug>/prototype/` に作る（媒体が複数ならサブディレクトリに分ける。Web の試作は `file://` で開いて動く静的な HTML に限る）。媒体ごとに `/show-prototype` で往復し、人の宣言・未反映の指摘 0 件・すべての場面を一度は見せたこと、の 3 つがそろったら固め終わりとして、決定の表・`/demo` に写せるシナリオの表・未決・範囲外を `docs/features/<slug>/ux.md` に書き出す。対話前提で、人がいない（headless）起動では試作を作ったところで停止し、`ux.md` は書かない。`/define-feature` から呼ぶ配線は含まない（Issue #331）。
- **試作を人に見せて直したい点を集めるスキル `/show-prototype` を足した（Issue #329）。** 試作のディレクトリを受け取り、Web の試作は HTML をブラウザで開いて人が自分で触り、CLI・API・バッチの見本は試作にあるものを場面ごとに会話へ示す。指摘は試作のディレクトリの `feedback.md` に記録して試作へ反映し、人が「これで固める」と言うまで往復する。対話前提で、人がいない（headless）起動では試作を見せずに停止する。実装済みの機能の確認は従来どおり `/demo`・`/demo-e2e` が担う。
- **harness runtime に、`llm` 種類が起動する `claude` へ渡す permission mode の設定を足した（環境変数 `HARNESS_CLAUDE_PERMISSION_MODE`。Issue #299）。** 設定されていれば値をそのまま `--permission-mode` で渡し、設定されていなければ渡さない（これまでどおり `claude` の既定）。値は検査しない（受け付けるモードは `claude` の版が決め、不正な値は `claude` が起動時に拒否する）。run には記録しないので、`run`・`resume`・`approve`（`contract start`・`contract resume`・`predict-conflicts` を含む）のプロセスごとに設定する。渡したモードは各ステップの記録（`argv`）に残る。薄い `/impl` は利用者が設定していなければ `auto` を渡す。

- **`/pr-merge` が、マージのリスク区分（`自動マージ可`／`人間判断`）と根拠を判定して PR にコメントで残すようにした（Phase 3.5。判定は `scripts/merge-risk.sh`。Issue #304）。** 区分は承認ゲートを変えず、マージもしない。`自動マージ可` は、変更パスがすべて自動マージ可の規則（ドキュメント・テストの追加等）に一致し、CI が pass で、レビューが 1 件以上あり、blocking でないときだけ。規則はリポジトリの base ブランチの `.claude/merge-risk-rules.txt` で上書きできる（`docs/customization.md`）。
- **`/impl` の完了報告に、失敗・差し戻しの原因区分（文脈不足／権限不足／性能不足）と対処の向きを足した（Issue #304）。** `ticket-worker`・`/para-impl` の返却はその区分をそのまま運ぶ。
- **`ticket` ワークフローが作る PR 本文に「振る舞いの一覧」の節を足した（Issue #304）。** 実装ステップが返す `behaviors`（テスト名・E2E のケース名・公開関数のシグネチャと、それが保証すること）を表で載せる。変更した振る舞いが無ければ「なし」と書く。

### 変更

- **`/define-feature` が、ヒアリングの冒頭（「何を作りたいか」「誰が使うか」を聞いた直後）に利用者が触れる面の有無を判定し、あれば `/define-ux` を呼んで固まった UX の決定（`docs/features/<slug>/ux.md`）を受け取ってから要件と仕様の作成へ進むようにした（Issue #331）。** 判定は根拠を添えた 1 問で人に確かめる。`ux.md` が既にあれば `/define-ux` を呼ばずに使い、試作だけがあれば `/define-ux` で再開させる。触れる面が無い・人が飛ばすと言った場合は従来の流れのまま進む。UX の決定のうち利用者が観測できる振る舞いは受入基準に落とし、配置・見た目は「画面・API設計」節から試作を参照する（同じ節にシナリオと受入基準の対応表を置く）。人がいない（headless）起動では `/define-ux` を呼ばず、`ux.md` が無く触れる面があれば問いを返して止まる。仕様クリティークは変えていない。
- **機能仕様の退役の手順（`docs/ai-driven-development-strategy.md` 4.4）と `/create-adr promote` が、`docs/features/<slug>/`（`ux.md`・試作）も扱うようにした（Issue #331）。** 昇格判定は同じ slug の `ux.md` も対象に加え、削除ではディレクトリも一緒に消し、被参照の掃引ではディレクトリも末尾に `/` を付けて `retirement-sweep` に渡す。
- **`/show-prototype` が、`file://` で動かない試作の部分（`<script type="module">`・`fetch`）を `feedback.md` の表の「見送り」に入れず、表の外の `## 試作の制約` 節に書くようにした（Issue #330）。** 表には人の指摘だけが残る。完了報告には「見せた画面・場面」と「試作の制約: N 件」の行を足し、Web とゲームの画面の流れでは画面ごとにひと通り見たかを人に確かめてから報告する。
- **`scripts/pr-merge-preflight.sh` の出力に `files`（変更ファイルごとのパス・リネーム前のパス・変更の種類・増減行数）を足した（Issue #304）。** REST（`gh api .../pulls/<n>/files --paginate`）で取るので、gh の呼び出しが 1 回増える。取得に失敗しても preflight は止まらず、`files` が null になる。
- **`ticket` ワークフローの実装ステップの出力スキーマ（`implement-result.json`）に必須の `behaviors` を足した（Issue #304）。**
- **harness runtime が対応するプラグイン版の上限を 6.0.0 に上げた（`PluginMaxExclusive`。範囲は `>=4.9.0 <6.0.0`）。** 薄い `/impl` を載せるプラグイン 5.x を受けるため。下限は 4.9.0 のまま。
- **`ticket` ワークフローの実装ステップ（`implement`）が、`/self-review` の `self_review: incomplete`（レビュアーと合流できなかった。#262）を `review_incomplete` として返し、PR へ進めず失敗（`self_review_incomplete`）で止まるようにした（Issue #299）。** これまで runtime はこの返却を区別しておらず、合流できなかった実装が `pass` のまま PR へ進みえた。旧 `/impl` が行っていた `/self-review` のやり直しは持たない（やり直すときは run を新しく始める）。
- **`/para-impl`・`references/star-parallel.md`・`references/join-gate.md`・`ticket-worker` の文面を、薄い `/impl` に合わせた（Issue #299）。** 旧 `/impl` の Phase 番号への参照と「`/explain-e2e` まで `/impl` が実施する」等の記述を直しただけで、リードと worker の役割分担・ループ・返却の分類は変えていない。

### 利用者が取る操作

- **リリースの順序**: この変更を含む `main` のマージの後、(1) 人が `runtime/vX.Y.Z` のタグを打ち、`harness` CLI を Release で配る（Actions が動かない間は `make dist VERSION=X.Y.Z` と手動の Release）→ (2) プラグイン 5.0.0 のリリース PR、の順に出す。プラグインだけ先に 5.0.0 へ更新すると、`/impl` は `harness` が無い・版が合わないことで止まる。
- **`/impl` を使う前に `harness` CLI を導入する**（`runtime/README.md`「導入」。GitHub Releases の `runtime/vX.Y.Z` のバイナリを PATH へ置き、`harness setup`・`harness version` で確かめる）。CLI は `>=4.9.0 <6.0.0` のプラグインに対応する版を使う。
- **`auto` が使えない環境・アカウントでは、`HARNESS_CLAUDE_PERMISSION_MODE` に使えるモードを設定する**（例: `acceptEdits`。`claude --help` の `--permission-mode` の選択肢から選ぶ）。`auto` を使わず settings の allow だけで動かしたい場合も同じ環境変数で上書きする。子プロセスが拒否された操作は、対話での許可を求められずに失敗する。
- **`/impl` を対話で使い、レビュー対応・マージを `/pr-review-respond`・`/pr-merge` で行っていた場合**、`/impl` の案内に従い `harness resume <run> --input respond|ready` を使う（`/pr-review-respond`・`/pr-merge` を直接呼ぶこともできるが、その場合 run は `review` で待ったまま残る）。
- **不要になった run の状態**（`~/.local/state/claude-harness/runs/<run-id>/`）は `harness runs` で確かめ、`harness cancel <run>` で止めてから消す。
- **プロジェクトの `.claude/skills/` に `impl` のオーバーライドを置いている場合**、そのオーバーライドは散文の旧フローのまま動き続ける。薄い `/impl` に合わせるかを判断する。

---

## 4.9.0

### 追加

- **harness runtime（`runtime/`。プラグインの配布物には含まれない）に、flywheel の接続契約 v1 の面 `harness contract start|status|resume|cancel` を足した（Issue #274）。** 契約は flywheel（`docs/features/m3-invoker-delegation.md` 決定 M3H2）が定め、harness が合わせる。各コマンドは `{"contract_version": 1, "run_id", "state", "summary", "requested_action", "artifacts", "cost_usd"}` の JSON を 1 つ出し、出力できたら終了コード 0 で終わる（待機・成功・失敗は `state` で表す）。
  - ゲートは `requested_action` へ写す。`decider: human` の input 型ゲート（`design-deviation`・`review-human`）は `approve`／`human`、observe 型は `observe`、`ci-pending`・`review` のように resume で進められるものは `answer`／`parent`。対応表は `docs/harness-runtime-design.md` §5.6.1。
  - 既存の `run`/`status`/`resume`/`cancel` の出力と終了コード（0 成功・1 失敗・2 使い方の誤り・3 待機・4 停止）は変えていない。

- **harness runtime の配布の仕組みを入れた（Issue #275・設計 §6.4・§6.5・§7）。** プラグインの配布物（`plugin/`）は変わらない。
  - 定義とスクリプト（`runtime/workflows/`・`plugin/scripts/`〔`tests/` を除く〕・`plugin/agents/`）をバイナリへ埋め込み、初回の `run` / `validate` で `~/.local/share/claude-harness/runtime/<CLI の版>/`（`$HARNESS_DATA_DIR`・`$XDG_DATA_HOME` で変えられる）へ展開して使う。`--workflow-dir`・`--scripts-dir` は開発用として残る。
  - `harness setup`（`claude plugin marketplace add` / `claude plugin install` を済んでいなければ呼び、導入済みのプラグインの版を照合する）と `harness version [--json]` を足した。
  - 版の照合: 呼び出し元が `HARNESS_PLUGIN_VERSION` でプラグイン版を渡すと、CLI の対応範囲（4.9.0 から `>=4.9.0 <5.0.0`）の外なら更新すべき側を示して終了コード 5 で止まる。run は開始時の CLI の版を記録し、CLI を更新した後の `resume` は開始時の版の展開ディレクトリの定義で続ける（無ければ止めて、開始時の版での `resume` か `cancel` を案内する）。
  - リリース用の GitHub Actions（`.github/workflows/release-runtime.yml`）。タグ `runtime/vX.Y.Z` の push でのみ起動し、`darwin/arm64`・`darwin/amd64`・`linux/amd64`・`linux/arm64` のアーカイブと `checksums.txt` を GitHub Release に置く。タグは人が打つ。成果物の一覧と導入手順は `runtime/README.md`。

- **harness runtime に、衝突の予測だけを返す読み取り専用の口 `harness predict-conflicts` を足した（Issue #288）。** 同じリポジトリの複数 Issue（2〜20 件）について、実装で触りそうなファイルと、組ごとの共有ファイル・依存の向きを予測し、JSON（`schema: harness.conflict-prediction/v1`）を 1 つ出して終了コード 0 で終わる。並列にするかは決めない（決定は呼び出し元の flywheel）。作業ツリー・ブランチ・Issue は変更しない。
  - Issue ごとに `issue-conflict-predictor` を 1 回起動し、組の突き合わせは runtime が決定的に行う。共有ファイルは除外せず、lockfile 等に `merge_friendly`、git が無視するパスに `ignored` の印を付ける。
  - `--max-budget-usd` は口全体の上限（既定は件数 × 1 USD）。1 件分に満たない Issue は起動せず `budget_exhausted` として出す。
  - 出力の形は `docs/harness-runtime-design.md` §5.4.1。`/para-impl` はこの口を呼ばない（散文のまま。予測は従来どおり Task で `issue-conflict-predictor` を呼ぶ）。

### 変更

- **harness runtime が対応するプラグイン版の下限を 4.9.0 に上げた（`PluginMin`）。** 4.8.x のプラグインは下の #279・#282 の修正を含まず、runtime の `ticket` ワークフローが実装の段で完走しないため。範囲外のプラグインでは `run`・`resume`（`contract` を含む）が終了コード 5 で止まり、プラグインの更新を案内する。

- **エージェント `feature-implementer` の `tools` に `StructuredOutput` を足した（Issue #282）。** runtime は implement・fix を `claude -p --json-schema --agent claude-harness:feature-implementer` で起動する。エージェントの `tools` は許可リストとして働き、`StructuredOutput` が無いと型付きの出力が付かず `invalid_output` で失敗していた（`--allowedTools` では足せない）。`/impl`・`/para-impl` からの通常の呼び出し（`--json-schema` なし）には影響しない。

- **エージェント `issue-conflict-predictor` の `tools` に `StructuredOutput` を足した（Issue #288）。** runtime は `claude -p --agent claude-harness:issue-conflict-predictor --json-schema ...` で起動し、`tools` に `StructuredOutput` が無いと型付きの出力が付かず予測が失敗していた（`feature-implementer` の #282 と同じ）。`/para-impl` の呼び方（Task）では使わない道具が 1 つ増えるだけで、振る舞いは変わらない。
  - `harness predict-conflicts` が実物で予測を返すのは、この変更を含む版のプラグインを導入してから（子の `claude` はインストール済みのプラグインからエージェントを解決する）。

### 修正

- **harness runtime の `ticket` ワークフローで、失敗ログが空の CI の red（ジョブが起動しなかった等）を `fix` へ差し戻さず、`ci-pending` ゲートで止めるようにした（Issue #278）。** これまでは直すべき失敗が無いまま実装の修正に回っていた。

- **harness runtime の `contract status`・`contract resume` で、版の不一致で続けられない run の `requested_action` を `observe` × `human` にした（Issue #283）。** これまでは元のゲートの操作のまま理由が `summary` にしか出ず、呼び出し側が同じ操作を繰り返しえた。

- **harness runtime の llm ステップが、同梱の出力スキーマを claude CLI に拒否されて起動しない問題を直した（Issue #279）。** 同梱スキーマ（`runtime/workflows/schemas/*.json`）は先頭に `"$schema": "https://json-schema.org/draft/2020-12/schema"` を持ち、claude CLI（2.1.283）は `--json-schema` に渡したそれを `no schema with key or ref ...` で拒否していた。`--json-schema` へ渡す前に最上位の `$schema` だけを落とすようにした。定義のファイルは変えていないため、run が記録する定義は変わらず、runtime 側の structured_output の検証は従来どおり draft 2020-12 で行う。

- **`scripts/worktree-setup.sh` が、統合ブランチ（base）や既存の作業ブランチが remote に無いのに「在る」と判定することがある問題を直した（Issue #271）。** `git ls-remote --heads origin <b>` のパターンは末尾一致（パス要素単位）のため、`<b>` が無くても `feature/<b>` のような別ブランチが在ると成功していた。base の存在確認（`verify_base_remote`）と既存リモートブランチの確認（`remote_branch_exists`）を、`refs/heads/<b>` と完全一致する ref があるかで判定するようにした。
  - `/impl`・`/para-impl` の SKILL.md にある統合ブランチの存在確認の例も同じ判定に直した。
  - `plugin/scripts/tests/test-worktree-setup.sh` に、末尾一致の別ブランチだけが remote に在る場合に base を「無い」と判定するケースを足した。

### 利用者が取る操作

- **プラグインのファイルをそのまま使っている場合は何もしなくてよい。**
- **harness runtime（`harness` CLI）を使う場合は、プラグインを 4.9.0 以上へ更新する**（`/plugin marketplace update masanami-harness` の後に `/plugin update claude-harness@masanami-harness`）。4.8.x のままだと CLI が終了コード 5 で止まる。
- **プロジェクトの `.claude/skills/` に `impl`・`para-impl` のオーバーライドを置いている場合**、この修正は自動では入らない。統合ブランチの存在確認を `git ls-remote --exit-code --heads origin "{base}"` のまま使っているなら、上の SKILL.md と同じ完全一致の判定に直す。

---

## 4.8.1

### 修正

- **`/impl` の中で feature-implementer が `/self-review` のレビュアーの結果を受け取る前に返却する問題を直した（Issue #262）。** サブエージェントの中から `run_in_background` を指定せずに Task ツールを呼ぶと、結果ではなく起動通知（`Async agent launched`）が返る。サブエージェントはターンを終えた時点で呼び出し元へ返却されるため、feature-implementer がレビュアーを起動したまま返却し、レビュアーの結果は上位のセッションへ後から届いていた（実測: Claude Code 2.1.283・headless で再現）。
  - `/self-review`（標準モード・掃引モード）・feature-implementer・`/impl`・ticket-worker のサブエージェント起動に `run_in_background: false` を明示した。起動通知だけが返った場合は 1 回だけ起動し直し、それでも結果が得られなければ「合流できなかった」として扱う。合流ゲートの正本（`skills/para-impl/references/join-gate.md`）にも、起動通知の受領は終端返却ではないことを足した。
  - **`/self-review` の報告の先頭に `self_review: complete | incomplete` の行を足した。** レビュアーと合流できずに終わった場合は `self_review: incomplete` と未回収の委譲先の名前（`unrecovered:`）を出す。この行が無い報告は `incomplete` として扱う。
  - feature-implementer は `self_review: incomplete` を受けたら `/self-review` をやり直さず、その 2 行を先頭に置いて返す。`/impl` はそれを受けて `/self-review` を 1 回だけ最初から実行し直す（feature-implementer は再委譲しない）。やり直しも `incomplete` なら Phase 5 以降へ進まずに返す。
  - `make check` に `plugin/scripts/tests/test-foreground-subagent-spawn.sh` を足した。経路上のファイルの起動箇所がすべて `run_in_background: false` を持つこと、`self_review: incomplete` の契約が出す側・転記する側・やり直す側でつながっていることを固定する。

### 利用者が取る操作

- **プラグインのファイルをそのまま使っている場合は何もしなくてよい。**
- **`/self-review` の報告を機械的に読んでいる場合**は、先頭に `self_review:` 行と、`incomplete` のときの `unrecovered:` 行が増える。
- **プロジェクトの `.claude/agents/` / `.claude/skills/` に `feature-implementer`・`self-review`・`impl` のオーバーライドを置いている場合**、この修正は自動では入らない。オーバーライドでサブエージェントを起動している箇所に `run_in_background: false` を足す。

---

## 4.8.0

### 変更

- **プラグインの中身をリポジトリの `plugin/` 配下へ移し、`marketplace.json` の `source` を `"./"` から `"./plugin"` に変えた（Issue #255・V9）。** 移したのは `skills/`・`agents/`・`scripts/`・`bin/`・`hooks/`・`.claude-plugin/plugin.json`。**導入先に置かれるプラグインの中の構成（`skills/`・`agents/`・`scripts/`・`bin/`・`hooks/`）は変わらない**ため、`claude-harness-run` の target・`read-plugin-doc` の引数・`Bash(claude-harness-run:*)` の allow はそのまま使える。
  - **配布物からリポジトリのルート直下が外れる。** これまで導入先のキャッシュには `docs/`・`README.md`・`CHANGELOG.md`・`LICENSE` も入っていたが、以後は `plugin/` の中身だけが入る（実測: 更新後のキャッシュは `.claude-plugin` `agents` `bin` `hooks` `scripts` `skills` のみ）。プラグインは実行時に `docs/` を読まない前提で作られているため、動作への影響は無い。
- **`plugin/LICENSE` を置いた（Issue #257）。** `plugin/` への移動でルートの `LICENSE` が配布物から外れたため、同じ内容の実ファイルを配布物の中にも置く。2 つの内容がずれると `make check`（`plugin/scripts/tests/test-license-sync.sh`）が失敗する。
- **リポジトリのルートに `Makefile` を置き、`make check` を品質ゲートの入口にした（開発者向け。配布物には入らない）。** 現時点では bash テスト全件（`plugin/scripts/tests/*.sh`）を順に実行し、失敗したテスト名を集計して 1 本でも落ちれば非 0 で終わる。
- **`model: opus` を指定したスキル・エージェントの `effort` を、Opus 5.5 向けに一段ずつ下げた（Issue #264）。** Opus 5.5 で既定の effort が `high` から `medium` に変わり、Opus 4.8/4.7・Fable 5 の頃に決めた値では一段ずつ高すぎる前提になっていたため。
  - `xhigh` → `high`: `code-reviewer`・`design-reviewer`（agent）、`define-feature`（skill）。
  - `high` → `medium`: `impl`・`para-impl`・`create-adr`・`promote-verify`・`reduce-debt`・`tdd-impl`（skill。`tdd-impl` は `model` 未指定だが、多くは Opus 5.5 のセッションで動くため `impl` とそろえた）。
  - 据え置き: `defect-sweeper`（`high`）・`e2e-engineer`・`create-e2e`・`pr-review-respond`（`medium`）・`pr-merge`（`low`）と、`model: sonnet` のものすべて。対応表と据え置きの理由は `docs/customization.md` §7。

### 利用者が取る操作（effort の見直し）

- **プラグインのファイルをそのまま使っている場合は何もしなくてよい。** 更新すると新しい値が効く。
- **プロジェクトの `.claude/agents/` / `.claude/skills/` に同名のオーバーライドを置いている場合、そのファイルの `effort` は自動では変わらない**（プロジェクト側が優先するため）。プラグインの値に追従させたいなら、オーバーライドの `effort` を上の変更後の値へ直す。以前の深さを保ちたい場合（Opus 4.x・Fable 5 で動かしている等）は、オーバーライドの `effort` をそのまま残すか、旧値（`xhigh` / `high`）を明示する。

### 利用者が取る操作（V9）

実測環境: Claude Code 2.1.278・macOS。`CLAUDE_CONFIG_DIR` を一時ディレクトリへ向けた**隔離環境**で、旧構成（4.7.0・`source: "./"`）を導入してからマーケットプレイス側を新構成へ進めて測った。マーケットプレイスの型は `directory`（ローカルパス）と `git`（URL 指定。ローカルの HTTP サーバー越し）の 2 通りで、結果は同じだった。

- **マーケットプレイス経由で導入済みの環境は、再インストール不要。通常どおり更新するだけでよい**（`/plugin` の管理画面から更新、または `claude plugin marketplace update masanami-harness` → `claude plugin update claude-harness@masanami-harness` → 再起動）。実測では `installed_plugins.json` の `installPath` が新しい版のキャッシュへ切り替わり、その中身は従来と同じ構成だった。
- **更新が取り込まれるのは、この変更を含む版へ `version` が上がったとき**。実測では、マーケットプレイス側が新構成（`source: "./plugin"`）へ進んでも `version` が同じ間は `already at the latest version` となり、導入済みのキャッシュ（旧構成）がそのまま使われ続けた。壊れもしないが、追従もしない。
- **PATH 上へコピーしたランチャー（`claude-harness-run`）は入れ直さなくてよい。** コピーは `installed_plugins.json` の `installPath` からプラグインルートを解決するため、更新後は新しい版を指す（実測で確認）。
- **`--plugin-dir` でローカルの checkout を読ませている場合は、指定を `<checkout>/plugin` へ変える**（`claude --plugin-dir /path/to/claude-harness/plugin`）。`CLAUDE_HARNESS_ROOT` を設定している場合も同様に `<checkout>/plugin` を指す。**リポジトリのルートを指したままだと、エラーにならずに `claude-harness:` のスキルが 1 つも見えなくなる**（実測・各 1 回: 同名プラグインを導入済みの環境でも 0 件になった。`--plugin-dir` を外すと導入済みの分が見える＝ルートの指定が導入済みの同名プラグインを隠す）。ランチャーは `CLAUDE_HARNESS_ROOT is set but is not a plugin root` で exit 69 になる。
- **同名のプラグインを導入済みの環境で `--plugin-dir` を併用すると、スキルは `--plugin-dir` 側が読まれる一方、PATH 上のランチャーは導入済みのキャッシュ側を解決する**（実測。スキルの Base directory は checkout、`claude-harness-run --plugin-root` はキャッシュを返した）。checkout のスクリプトを動かしたいときは `CLAUDE_HARNESS_ROOT=<checkout>/plugin` を設定して起動する（これで両方が checkout を指すことを実測で確認）。この挙動自体は今回の移動の前後で変わらない。
- **実測できなかった範囲**: ① GitHub をソースにした実際のマーケットプレイス（`masanami/claude-harness`）での更新——マージ前には測れないため、同じ `git` 型のローカル URL で代用した。② 更新後の**導入済みプラグイン**からのスキル起動——隔離環境は未ログインのため `claude -p` を実行できなかった（`claude plugin details` がスキル 23・エージェント 22・フック 1 を認識し、`claude plugin validate` が通ることまでは確認。スキルの起動とランチャー経由のスクリプト実行は `--plugin-dir plugin` で確認した）。③ 利用者の実環境（`~/.claude/plugins`）の書き換えを伴う確認、`/plugin` 管理画面（対話 UI）からの更新、自動更新の経路、project スコープでの導入、Windows・Linux。

---

## 4.7.0

### 追加

- **`/init-project` が生成する `.claude/settings.json` に `permissions.ask` を書くようになった（Issue #238）。** ベース ask の正本は `skills/init-project/scripts/base-ask.json`（新設）で、中身は**本番へ反映されるリリース系**: `git tag` / `git push --tags` / `git push --follow-tags` / `gh workflow` / `gh release` / `cdk deploy` / `cdk destroy` / `npm run cdk` / `npx cdk`。
  - `deny` ではなく `ask` にしたのは、これらが「人間が意図してやることはあるが、自走セッションが単独でやってはいけない」操作だからである。**`ask` は headless（`claude -p`）では実質 deny として働き、対話セッションでは人間が判断できる**ため、自走委譲だけを止められる。切り分けの正本は `docs/settings-governance.md` §1.1。
  - `.devcontainer/claude-settings.json`（`/init-devcontainer`）には **`ask` を入れない**。コンテナ内には承認する人間がいないため、`ask` が静かに全拒否へ倒れるのを避ける（`/init-devcontainer` は従来どおり `base-deny.json` だけを読む）。
- **`claude-harness-run preflight` に advisory チェック `settings_allow_overreach` を足した（Issue #238）。** 「実行するプログラムを引数で指名できる」allow（`Bash(npm:*)` / `Bash(docker:*)` / `Bash(bash:*)` 等）が在るために、`deny` / `ask` が別名の呼び出しで迂回されうる状態を指摘する。呼び出し形の正本は `skills/init-project/scripts/general-exec-allow.json`（新設）。
  - **この指摘は 0 件にすることを目的としない。** ツールチェインの allow を外せば開発そのものが止まるため、`/init-project` の提示するスニペットをそのまま使っていても finding は残る。目的は「`deny` / `ask` が実効的でない範囲」を毎回明示することで、blocking にしないのもこのためである。
  - 検査項目は 8 件から **9 件**になった（`counts.checks` が 9 になる）。`findings[]` のうち本検査だけは `items`（`{rule, found_in, permits}`）に加えて `weakened`（迂回されうる deny / ask の一覧）を持つ。

### 変更

- **ベース deny に 3 件追加した（Issue #238）**: `Bash(git push --force-with-lease:*)` / `Bash(docker run:*)` / `Bash(docker exec:*)`。`--force` / `-f` を deny しながら等価な履歴破壊の経路（`--force-with-lease`）を allow で開けていた矛盾を解消し、`docker run -v /:/host …` の 1 文字列でホスト FS 全域・認証情報へ到達する経路を塞ぐ。
- **`/init-devcontainer` が生成する `.devcontainer/claude-settings.json` の deny も 3 件増える。** 同じ `base-deny.json` を読むため（重複を避けるための共有であり、意図した波及）。`ask` は入らない（上記）。
- **`user_settings_snippet` の allow を 2 か所狭めた（Issue #238）**:
  - `Bash(git push --force-with-lease:*)` を**削除**（上記 deny へ移した）。
  - infra の `Bash(docker:*)` を **`Bash(docker compose:*)` / `Bash(docker ps:*)` / `Bash(docker logs:*)` の 3 件へ置き換え**（`docker run` を落とす）。
- **`generate-settings.sh` の stdout に `ask_count` が増えた。** 既存フィールドの意味は変わらない。冪等マージは既存の `permissions.ask` を保持しつつ生成側の非重複分だけを足す（`allow` を削らないのは従来どおり）。
- **保証の範囲を `docs/settings-governance.md` §3.1 に明記した。** 保証するのは **「呼び出し側の 1 つの文字列だけで、事前準備なしに `deny` / `ask` 対象へ到達できないこと」**の 1 点だけである。`deny` / `ask` は前方一致であり `git -C <path> push origin v1.2.3` を取り逃がす（Claude Code 2.1.270 実測）。`npm run` / `make` が起動する子プロセスにも permission 判定は適用されない。**完全な封じ込めは達成できない**ことを認めたうえで、残る範囲を `settings_allow_overreach` で可視化する設計にしてある。同節に Issue #238 が挙げた経路ごとの現況表（塞がれないものを含む）を置いた。

### 利用者が取る操作

- **既に導入済みのプロジェクトは何もしなくてよい（遡及適用はしない）。** 生成物はテンプレート追従を持たないため、`ask` も狭めた allow も自動では反映されない。反映したい場合は `claude-harness-run skills/init-project/scripts/generate-settings.sh --target ".claude/settings.json"` を再実行する（`deny` / `ask` の不足分だけがマージされ、既存の `allow` は削られない）。
- **ユーザー設定の `allow` から `Bash(git push --force-with-lease:*)` と `Bash(docker:*)` を外すかは各自の判断**。外さなくても新しい `deny` が優先するため `docker run` / `git push --force-with-lease` は止まる（deny は allow に優先し、`bypassPermissions` でも効く）。
- **リリースを自動化しているリポジトリは、生成された `permissions.ask` から該当行を外す。** 例えば CI ではなくエージェントにタグ付与をさせている場合、`Bash(git tag:*)` の ask が headless で拒否として効く。
- **docker を使うプロジェクトでは `preflight` の `settings_base_allow`（advisory）が新しい 3 件を不足として挙げる。** 期待 allow はスニペットから導出するため、ユーザー設定に `Bash(docker:*)` しか無い環境では `Bash(docker compose:*)` / `Bash(docker ps:*)` / `Bash(docker logs:*)` が「どこにも無い」と出る。`remediation` のとおりユーザー設定へ足すか、指摘のまま運用するかは判断でよい（advisory なので exit 0）。
- **`preflight` が `settings_allow_overreach` で warn を返すようになる。** exit code は 0 のまま（advisory のため `status` は `warn`）。CI 等で `status == "ok"` を条件にしている場合は `counts.blocking == 0` での判定へ変えること。

---

## 4.6.0

### 破壊的変更

- **同梱サブコマンド `claude-harness-run doctor` を `claude-harness-run preflight` へ改名した（Issue #244）。** Claude Code 本体のセッション内コマンド `/doctor` と同名で役割が違い、取り違えやすかったため。**旧名 `claude-harness-run doctor` は動作しなくなる**（後方互換のエイリアスは置かない。ランチャーは `scripts/<名前>.sh` で解決するため、旧名では該当スクリプトが見つからずエラーになる）。
  - ファイルは `scripts/doctor.sh` → `scripts/preflight.sh`、`scripts/specs/doctor.md` → `scripts/specs/preflight.md`、`scripts/tests/test-doctor.sh` → `scripts/tests/test-preflight.sh` に移った。診断の内容・引数・stdout の JSON・終了コードは変わらない。stderr の要約行の接頭辞は `doctor:` から `preflight:` になる。
  - 本体の `/doctor` は変わらない（本プラグインとは無関係）。

### 変更

- **`/init-project` が生成する `CLAUDE.md` を棚卸しした（Issue #237）。** 公式の memory ガイド（1 ファイル 200 行未満を目標／コードベースから導ける内容は削り、pitfalls・rationale・ツール既定と異なる規約を残す）に合わせ、**次の 4 節を生成しなくなった**: `## プロジェクト概要`（architecture overview）・`## 技術スタック`（dependency list）・`## ドキュメントマップ`（directory layout。かつ「作成予定」の行が未実在パスを常時ロードさせていた）・`## 開発原則`（YAGNI/KISS/DRY。ツール既定と異なる規約ではない一般論で、検証できない曖昧さの典型）。`### 命名規則` の表も落とし、既存構造から導けない `### 新規ファイルの置き場` だけを残した。
  - 残した節は `## 開発規約`（ブランチ・コミット）・`## テスト方針`・`## 品質方針`（具体的なゲートのみ）・`## よく使うコマンド`。
  - **実測**: 代表的なプロジェクト形状（Node/TS の Web アプリ）で置換した生成物は **42 行**（従来のテンプレートは置換前で 68 行、置換後は表が埋まるためさらに増えていた）。`scripts/tests/test-claude-md-template.sh` がこの行数と節構成を機械で固定する。
  - 生成物の末尾に、セッション内 `/doctor`（Claude Code v2.1.206 以降）で棚卸しできる旨の案内が 1 行入る。**同梱の `claude-harness-run preflight` とは別物**（あちらは settings の allow/deny と生成物の追従を見るもので、行数は見ない）。
- **`/init-project` の生成物へ harness／プラグイン固有の語を書かない規定を追加した（Issue #239）。** 対象はスキル名（`/para-impl` 等）・ランチャー名（`claude-harness-run`）・プラグイン配下パス・harness のフロー名。`skills/init-project/SKILL.md` ステップ4 に明記し、混入を `claude-harness-run preflight` の新しい advisory チェック **`claude_md_harness_terms`** が検出する（検出語の正本は `skills/init-project/scripts/harness-terms.json` の固定語と、`skills/` 配下から実行時に導出するスキル名）。ステップ7 の完了報告は**会話に出す案内であって生成物ではない**ため対象外である旨も線引きとして書いた。
- **tracked の `.claude/settings.json` へ運用 allow を手で追記するのを非推奨にした（Issue #239）。** deny 専用の割当と併存させると運用 allow の置き場の正本が 2 つになり、しかも tracked の allow は trust 未承認のクローンと headless では効かない。チームで揃えたい場合は README／オンボーディング手順で各自のユーザー設定への追記を案内する。**`/init-project` が tracked へ allow を決して書かないことは変わらない**（`docs/settings-governance.md` §1 に決定事項として明文化した）。

### 利用者が取る操作

- **`claude-harness-run doctor` を呼んでいる独自のドキュメント・プロンプト・スクリプトがあれば `claude-harness-run preflight` へ書き換える**（フォールバックで `bash "<プラグインルート>/scripts/doctor.sh"` を直接呼んでいる場合は `scripts/preflight.sh` へ）。同梱のスキル・ドキュメント・テストは追随済み。permission の allow は `Bash(claude-harness-run:*)` のままで新名にも効くため、変更は要らない。
- **既存のプロジェクトの `CLAUDE.md` は何もしなくてよい。** 生成物はテンプレート追従を持たないため、既に生成済みの `CLAUDE.md` は変わらない。`claude-harness-run preflight` の `claude_md_sections` は**テンプレートから実行時に節を抽出する**ため、節が減ったことで新しい指摘が出ることもない（`claude_md_doc_map` は旧世代の生成物のために残してある）。
- **手元の `CLAUDE.md` を軽くしたい場合**は、セッション内で `/doctor` を実行すると trim 提案が得られる。上に挙げた 4 節が削る候補である。
- **tracked の `.claude/settings.json` に運用 allow を足しているリポジトリも、一斉是正は不要**（非推奨にしたのは「新たに手で足すこと」）。

---

## 4.5.0

### 追加

- **`/impl` を新設し、1チケットの実装フローの正本をここへ移した（Issue #233）。** `/para-impl` からは実装フローの手順そのものが無くなり、**fan-out（並列の起動）に徹する**形になった。`/impl` は通常のスキル（サブエージェントでは走らない）で、`/impl {番号} --base {base} --worktree {path}` の形で呼ぶ。
  - **経路の分岐は `--worktree` の有無ただ1つで決まる。** 在れば worktree の準備を呼び出し元が済ませたものとして該当 Phase をスキップし、E2E は `/create-e2e` までで切る（`/explain-e2e` は対話前提のためリードがメインセッションで実施する）。無ければ両方を `/impl` 自身が実施する。判定材料を2つ持たないため、経路の記述がずれない。
  - **並列度・直列化の決定権を上位層へ寄せた。** `/para-impl` は `--max-parallel` / `--serial` を受け取り、**そのとおりに**起動して判断し直さない。`issue-conflict-predictor` の予測は決定権を持たず、**`--max-parallel` を下回る方向にのみ**内側で追加直列化してよい（その事実と理由は 0 件でも完了報告に明記する）。**`--max-parallel` を渡さない従来の呼び方は後方互換**で、`/para-impl` 自身が並列度を決める。
  - 背景は ADR 0001 決定4「賢い調整層は常に1つ」。調整層が上位層と `/para-impl` の2つあり、全体の並列度・予算を見ている主体が居ない状態だった。

### 変更

- **`/para-impl` / `/impl` の Phase 番号を 1〜10 の通し番号にし、`feature-implementer` の内側を `Step a`〜`Step e` にした（Issue #235）。** 外側（`para-impl` / `impl`）と内側（`feature-implementer`）が独立した Phase 番号を持ち、同じ `Phase N` が層によって別工程を指していた。あわせて外側にあった `Phase 4-5` という範囲表記を解消し（`N-M` は階層専用の記法に統一）、欠番も無くした。内側の小節は `Step a-1`〜`Step e-3`。
  - **フロー図に必須ゲートの反復を描いた。** 凡例（`↓` 次へ進む / `↺` 同じ Phase 内の反復（上限あり） / `✗` 反復では解消しない失敗）を導入し、内側の `/quality-check` 最大3回リトライと、3回で解消しない場合の `failure` → チケットスキップを**別の事象として**読める形にした。従来の図は反復を落としており「一発で落ちたら即スキップ」に読めた。
  - `docs/adr/0004-self-review-convergence-by-severity.md` は確定済み ADR のため**本文を書き換えず**、新旧対応の注記を追記した（旧番号の記述が意図的な例外として残る）。

### 利用者が取る操作

- 単一 Issue の実装は `/impl {番号}` を直接呼べる。**`/para-impl` 経由の従来の呼び方は引き続き動く**ため、既存の使い方を変える必要はない。
- **Phase 番号で手順を指している独自のドキュメント・プロンプト・スクリプトがあれば、新しい通し番号（外側 1〜10）と `Step a`〜`e`（内側）へ追随させる。** 同梱のテスト・ドキュメント側は追随済み。

---

## 4.4.0

### 破壊的変更

- **`/init-project` が生成するプロジェクト `.claude/settings.json` を deny 専用にした（Issue #227 / #226）。** 運用上の allow（`Bash(claude-harness-run:*)`・git / gh・`cd`・パッケージマネージャ・テストランナー・infra）は tracked に書かず、**ユーザー設定 `${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json` 向けのスニペット**（stdout の `user_settings_snippet`）として提示する。`Bash(bash:*)` はどの層にも出力しない（在ると deny がその層から迂回可能になる）。割当と根拠は [`docs/settings-governance.md`](docs/settings-governance.md)。
  - **既存の導入済みプロジェクトは触らない。** 冪等マージは既存の allow を削らないため、再実行しても tracked の allow は残る（動作は変わらない）。deny 専用にしたければ、そのリポジトリの判断で手で外す。
  - `doctor` の `settings_launcher_allow` / `settings_base_allow` は、ユーザー設定または `.claude/settings.local.json` に在る allow を要件を満たすものとして受理する（Issue #222）。期待 allow はスニペットから導出する。
- **`quality-check-runner` / `mutation-run` に渡すコマンドをシェル解釈しなくなった（Issue #223・セキュリティ）。** `Bash(claude-harness-run:*)` を allow すると、**その `settings.json` の `deny` を迂回して任意コマンドを実行できた**。両スクリプトが受け取ったコマンド文字列を `bash -c` に渡しており、permission マッチャは外側の `claude-harness-run …` しか見ないため、`Bash(rm -r:*)` / `Bash(git push --force:*)` / `Bash(sudo:*)` が素通りしていた。`doctor` の `settings_launcher_allow` はこの allow を是正として提示するため、**doctor に従うほど deny が無効化される**状態だった。
  - コマンドは空白で argv に分解して**直接実行**する。シェル構文（`;` `&&` `|` `>` `$(…)` `` ` `` クォート グロブ）を含む指定は、**どのゲートも実行せずに exit 4** で拒否する（リテラルとして黙って実行しない）。
  - **シェルを外すだけでは塞がらない**（`rm -rf …` を argv として実行できれば迂回は成立する）ため、実行してよいコマンドを [`scripts/config/command-allowlist.txt`](scripts/config/command-allowlist.txt) に**閉じた一覧**として列挙し、一致しないものは同じく exit 4 で拒否する。一覧の拡張路は**同梱ファイルの編集だけ**（環境変数・CLI フラグ・利用側リポジトリのファイルからは差し替えられない。差し替え可能にすれば、それ自体が任意文字列を通す別経路になるため）。
  - 一覧は**実行されるコマンドを固定する**。`npm run <script>` / `make <target>` / `cargo test` のように**プロジェクト自身の設定ファイルが実行内容を決める**形は許可し、`bundle exec <cmd>` / `uv run <cmd>` / `python3 -m <module>` / `npx --no <pkg>` のように**次のトークンが実行対象そのもの**になる形は「ラッパー」として扱って、**実行対象も一覧に載っていること**を要求する（`bundle exec rspec` ✅ / `bundle exec rm -rf /` ❌）。`cargo run` / `go run` / `cargo install` / `go install` / `dotnet exec` / 素の `node <ファイル>` のように**呼び出し側が実行対象を指名する形**は載せていない。
  - `--env` は **allowlist 方式**。渡せるのは**列挙された6つの変数名だけ**（`WALKTHROUGH_PROJECT_ROOT` / `WALKTHROUGH_OUT` / `WALKTHROUGH_SLOWMO` / `WALKTHROUGH_PAUSE_MS` / `WALKTHROUGH_HEADED` / `BASE_URL`）で、接頭辞一致ではない——`WALKTHROUGH_` で始まる未知の名前も拒否される。`PATH` / `NODE_PATH` / `PYTHONPATH` / `GEM_PATH` / `CLASSPATH` のような「どのプログラムが実際に走るかを変える」変数は処理系ごとに際限なくあり、禁止列挙では取りこぼすため。
  - **実行する実体は、検証時に `command -v` で解決した絶対パスを使う**（起動時に `PATH` を引き直さない）。`PATH` に相対エントリがある場合の解決と、**シェル関数への解決**は拒否する（`bash` の探索順では関数が `PATH` より先に一致するため、継承した `BASH_ENV` や `export -f` で許可名と同名の関数を注入されると実行ファイルではなく関数本体が動く）。シェル組み込み（`true` / `echo` / `printf`）と「`PATH` 上に無いだけのコマンド」は従来どおり通す（後者はツール未導入であり、当該ゲートの失敗として扱う）。
  - この allow が**何を許し・何を許さないか**は [`docs/script-launcher.md`](docs/script-launcher.md)「6. このランチャーを allow することの意味」が正本。

### 追加

- **機能仕様を「スライス（出荷の単位）」に切り、既定を最小スライス S1 にした（Issue #228）。** `/define-feature` は要件ヒアリングの最後に「それだけで出荷でき価値が出る最小の縦切り（S1）」を必ず問い、テンプレート `feature-spec.md` に必須節 `## スライス（出荷の単位）`（表＋ `実装対象: {スライス ID}` 行。初期値は S1 で、後続スライスへ進めるときに書き換える）と `## やらないこと`（範囲外の明示列挙）が加わった。受入基準は実装対象スライスの範囲に収め、`spec-critic` の `internal-consistency` レンズがこれを照合する。`/create-ticket` 要件モードは実装対象スライスの要件チケット **1件だけ**を起票し、タイトル末尾に `（S1）` を付ける。後続スライスは**前スライスの PR がマージされた後**に、人間または呼び出し側フローが機能仕様の `実装対象:` を進めて再実行する（`/pr-merge` の後処理には組み込まない）。スライス表の無い既存の機能仕様は従来どおり 1 チケットとして起票される（後方互換）。スライス（出荷単位）と粒度（スライス内の分割）の関係は [`skills/create-ticket/references/slice-vs-granularity.md`](skills/create-ticket/references/slice-vs-granularity.md)。

### 利用者が取る操作

- **新規に `/init-project` を実行したプロジェクトでは、完了報告に出るスニペットをユーザー設定に追記する。** 追記しないと headless 実行（`claude -p`）でスキルのスクリプト起動が permission 拒否される。チームで揃えたい場合は tracked の `.claude/settings.json` に手で追記してもよいが、その allow は各人が各クローンで trust を承認するまで効かない。
- **CLAUDE.md の品質コマンドが単一コマンドになっているか確認する。** `npm run lint && npm run lint:css` のようにシェル構文で繋いだコマンドや、パイプ・リダイレクトを含むコマンドは渡せなくなった。**プロジェクト側の1コマンド**（`package.json` の `scripts` / Makefile のターゲット等）にまとめ、それを渡す。`/quality-check` は exit 4 を品質 fail ではなく呼び出し方の誤りとして扱い、書き直しを促す。
- **同梱 allowlist に無いツールチェインを使っている場合**、そのコマンドは渡せない。`make` / `just` などのタスクランナー経由（プロジェクト自身の設定ファイルで定義する形）へ寄せるか、claude-harness へツール追加の PR を出す。**いずれの場合も黙って `pass` にはならない**が、2つの状態は別物なので混同しないこと:
  - **allowlist に無いコマンドを渡した** → **どのゲートも実行せずに exit 4**（stdout に JSON は出ない）。品質失敗でも未検証でもなく、**呼び出し方が契約に反している**状態。コマンドを書き直して再実行する
  - **そのゲートのフラグごと省略した** → そのゲートは `status: "skip"` になる。ゲートが1つも実行されなければ `result: "skip"` / exit 3（Issue #192 の安全網。`pass` に読み替えない）
- **環境変数の前置形（`FOO=bar npm test`）は使えない。** `claude-harness-run --env KEY=VALUE …` を使う。ただし `--env` で渡せるのは allowlist に列挙された変数だけになった（`WALKTHROUGH_PROJECT_ROOT` / `WALKTHROUGH_OUT` / `WALKTHROUGH_SLOWMO` / `WALKTHROUGH_PAUSE_MS` / `WALKTHROUGH_HEADED` / `BASE_URL`）。それ以外は exit 64 で拒否される。
- **`deny` の効く範囲を取り違えないこと。** この allow が保証するのは「**ランチャーへ直接渡した1つの文字列**で deny 対象コマンドへ到達できないこと」であり、許可コマンドが起動する子プロセス（`npm run` が `package.json` の指示で呼ぶもの、`make` のレシピ等）や、`mutation-run` 自身が復元に使う `git` には permission 判定が適用されない。**許可名がどの実体へ解決されるかも保証しない**——一覧が照合するのはコマンド名であり、`PATH` 上へ実行ファイルを置ける主体は `npm` / `jest` を別のバイナリへ差し替えられる（`PATH` の相対エントリ経由の差し替えと、シェル関数への解決だけは拒否する。検証後のファイル置換＝完全性は保証しない）。
- **`.claude/settings.json` に `Bash(bash:*)` などの汎用実行系 allow がある場合、deny による統治はそもそも成立していない。** 本修正はランチャー経由の迂回を塞ぐものであり、汎用実行系の allow はそれとは別に見直す必要がある（`/init-project` が生成する既定の allow には、スクリプトのフォールバック実行形のために現在 `Bash(bash:*)` が含まれる）。

---

## 4.3.0

### 追加

- **`/codex-task` を追加。** 区切られた1タスク（調査・雑務）を Codex へ委譲し、**結論だけ**を JSON で受け取る汎用の委譲経路。用途別スキルを増やすのではなく**汎用1本＋共通ランナー**の形をとる（スキルの `description` は全スキル分が常時ロードされるため、スキルを増やすこと自体が固定のコンテキスト費用になり、削減という目的と逆行する）。節約の実体は出力契約にある——入力は本文でなくパスで渡し、stdout は JSON 1 個に限定し、exit code で complete / partial / failed を分け、非信頼データを shell へ連結しない。
- 分ける軸は**権限（sandbox）**。`investigate` は `codex exec --sandbox read-only`、`chore` は `--sandbox workspace-write`。`danger-full-access` は使わない。`--mode` 未指定は `investigate` へ倒すが、**未知の値は倒さず拒否**する（綴り違いを黙って広い権限へ寄せないため）。
- **`chore` は commit・push・PR 作成を行わず、成果を作業ツリーに残す。** 「本番に影響する不可逆な操作の承認ゲートは委譲先へ渡さない」という規律を、ランナー側で機械的に担保する。commit を検出した場合は `commit_detected` を付けて `partial` に落とす。
- `codex-task-runner` を追加。Codex の自己申告を信用せず、schema 適合（required / 型 / enum / 追加 field 禁止）を local `jq` でも検証し、`investigate` での変更申告（`failed`）、空の `complete`（`failed`）、作業ツリーと変更申告の食い違い（`changes_mismatch` → `partial`）、commit の発生（`commit_detected` → `partial`）、出力サイズ予算超過（`output_budget_exceeded` → `partial`。結果は破棄しない）を決定的に検査する。作業ツリーの照合には ignored ファイルも含める（`.gitignore` 対象パスへの書き込みが照合を素通りしないため）。仕様の正本は [`scripts/specs/codex-task-runner.md`](scripts/specs/codex-task-runner.md)。
- **sandbox の実効権限を起動引数で固定する。** `workspace-write` の権限は利用者の `~/.codex/config.toml` から読まれるため、`sandbox_workspace_write.network_access=false` と `sandbox_workspace_write.writable_roots=[]` を `-c` で固定し、外部接続と対象リポジトリ外への書き込みを禁じる。`chore` の安全性がローカル設定次第で崩れる状態にしない。
- `--output-schema` は**同梱 schema と互換な schema 専用**。制約を狭める差し替え（`pattern` / `minLength` の追加、enum の絞り込み）は通し、契約を広げる差し替え（必須 field の増減・追加 field の許可・enum の拡張）は**起動前に exit 64 で拒否**する。固定契約の検査は変えないため、広げた schema をそのまま実行すると原因不明の `invalid_task_contract` になる。

### 利用者が取る操作

- `/codex-task` を使う場合は、認証済みの Codex CLI と `jq` を導入する（[導入手順](docs/getting-started.md)）。未導入は実行前提エラー（`result: "failed"`、exit 69）として報告され、黙って成功にはならない。
- `chore` モードは実行前に作業ツリーを清浄にしておく（`git status --porcelain` が空）。実行前から変更のあるパスは、Codex の変更申告との突き合わせから外れる。

---

## 4.2.0

### 破壊的変更

- **`/self-review` の収束条件が「指摘ゼロ」から severity しきい値へ変わった。** `converged: true` は**残指摘が無いことを意味しなくなった**（修正しきい値未満の指摘は残りうる）。呼び出し元が `converged` だけを見て残指摘の受け渡しを分岐していた場合は、**`residualFindings` を必ず読むように直すこと**（空でなければ全件が報告・転記される）。severity の順序と 2 つのしきい値（検証しきい値 = high / 修正しきい値 = medium 以上）は `skills/self-review/SKILL.md` の `convergence-canon` ブロック 1 箇所が正本。未知・欠落の severity は high として扱う（fail-closed）。決定と根拠: [ADR 0004 — self-review の収束を severity で切る](docs/adr/0004-self-review-convergence-by-severity.md)
- **`/self-review` から Codex shadow review（Step 2.5）を除去した。** 4.1.0 で追加した Phase 0/1 の比較運用は、21 実行の検証で「別モデルなら別の欠陥を見つける」という前提が支持されず終了した（固有の発見は 1 クラスのみ）。**`/codex-review` 単体は引き続き利用できる**が、`/self-review` から自動で併走することは無くなった。回収した収穫はレビュー観点として `agents/code-reviewer.md` へ統合済み。

### 追加

- **`/self-review sweep`（掃引モード）を追加。** 欠陥クラスのカタログで差分全体を 1 クラス 1 体で並列掃引し、検出 → 反証 → 報告までを行う（修正ループは回さない）。標準モードとは別手順で、共通で使うのは diff 収集・hunk 抽出・severity 語彙のみ。
- **`claude-harness-run doctor` を追加。** 導入先プロジェクトが本プラグインの現行版を使うための前提（PATH 上のランチャー／`.claude/settings.json` の allow ／`CLAUDE.md` の節・プレースホルダ・ドキュメントマップ）を診断する。**検出と提示のみで書き換えは行わない。** `/init-project` の Step 1 からも呼ばれる。stdout に JSON 1 個、exit `0`=ok/warn・`1`=blocking あり・`2`=実行前提の欠落。
- `agents/code-reviewer.md` の観点 D にテスト品質の 4 観点を統合した（組み込みの `/code-review` はテスト・fixture のハンクをスキップするため、テスト品質はここでのみ担保される）。

### 修正

- `/self-review` 標準モードの `residualFindings` の重複除去が `claim` を先頭 64 文字に切り詰めていた。先頭が同じで後半が異なる別々の残指摘が 1 件に潰れて消えるため、**`claim` 全文照合へ修正**した（掃引モード側は既に修正済みだった）。切り詰めの再導入は否定検査で塞いである。

### 利用者が取る操作

- `converged` を残指摘の有無の判定に使っている呼び出し側があれば、`residualFindings` を読む形へ直す（上記の破壊的変更）。
- 既に導入済みのプロジェクトでは `claude-harness-run doctor --project <dir>` を一度実行し、blocking の指摘（ランチャー不在・`Bash(claude-harness-run:*)` の allow 欠落）が出ないことを確認する。出た場合の是正コマンドは診断結果に含まれる。

---

## 4.1.0

### 追加

- `/codex-review`を追加。Codex CLIをread-only sandboxで実行し、code/design lane、finding verifier、集約を1つの構造化review capsuleとして返す。
- `/self-review`から、利用可能な場合にCodex review capsuleをshadow modeで併走できるようにした。現行Claude panelの収束判定・自動修正にはまだ合成しない。
- schema検証、timeout、lane/verifierの部分失敗検出、usage・wall time計測を備えた`codex-review-runner`を追加。部分失敗や不正出力を「指摘なし」として扱わない。

### 運用上の注意

- 本バージョンのCodex reviewはPhase 0/1の比較運用であり、正式なレビューゲートではない。Codexが利用できない場合もClaude reviewは継続し、Codex側は`not_run`として理由を報告する。
- 評価期間中は、品質比較とdefect proxyの測定のため、PR上の外部レビューを従来どおり維持する。

---

## 4.0.0

**GDD（Guarantee-Driven Development / 保証駆動開発）レジームを撤去した。** 保証台帳 `docs/guarantees.md` を駆動文書とし、保証 ID・裁可ラベル・索引ゲートで運用するレジームは**不採用**となり、機構ごと削除された。既定フローは **SDD ＋ コード正・テスト正**に一本化される。

- 決定と根拠: [ADR 0002 — GDD を不採用とし、計装のみ回収する](docs/adr/0002-gdd-not-adopted-salvage-instruments.md)
- 監査スキルの作り直し: [ADR 0003 — `/surface-audit` が `/guarantee-audit` を置き換える](docs/adr/0003-surface-audit-replaces-guarantee-audit.md)
- 既定フローの正本: [`docs/ai-driven-development-strategy.md` 4.4](docs/ai-driven-development-strategy.md)

**フェーズ宣言に依存していた分岐——(4) と (7)——は、`CLAUDE.md` に `## 開発フェーズ` 節が無い／`SDD期` と宣言していたプロジェクトでは元から発動していなかったため、スキルの挙動に変化がない。** 一方 **(1)(2)(3)(5)(6)(8) はフェーズによらず全プロジェクトに影響する**（監査スキルの改名・サブエージェント名の変更・スクリプトの削除・品質ゲートの `skip` 契約・昇格判定の mode 削除・**昇格判定が品質のスキップを許可しなくなったこと**）。とくに **(5) と (8) は GDD を一度も使っていないプロジェクトでも判定結果と exit code に影響する**ため、必ず確認すること。

### 破壊的変更

#### (1) `/guarantee-audit` → `/surface-audit`（改名＋機能の作り直し）

| 旧 | 新 |
|---|---|
| `/guarantee-audit bootstrap`（既存テストから台帳ドラフトを生成） | **廃止** |
| `/guarantee-audit drift`（台帳と実態の乖離を検出） | **廃止** |
| — | `/surface-audit`（**引数なし**。公開面 × テスト担保の診断） |

`/surface-audit` は台帳に依存しない。公開面（HTTP API・CLI・公開ライブラリ API・イベント・永続化スキーマ・UI）をカテゴリ側から列挙し、テストが実際に担保している振る舞いと突き合わせて、**テスト未担保の公開面（GAP）**を報告する。出力はトリアージ前提の候補であり、ファイル生成・修正・Issue 起票はしない。

- モード引数は受け付けない（`/surface-audit bootstrap` のような呼び出しは無効）。
- `skills/guarantee-audit/references/bootstrap-mode.md` / `drift-mode.md` は削除。`/surface-audit` は `SKILL.md` 1本で完結し `references/` を持たない。

#### (2) `agents/guarantee-auditor` → `agents/surface-auditor`

サブエージェント名が変わり、`verify` モード（台帳の約束文と参照先テストの意味整合を判定する）は廃止された。`subagent_type: 'claude-harness:guarantee-auditor'` を指定している自作スキル・自動化は**名称解決エラーになる**。`claude-harness:surface-auditor` へ置き換える（責務は「指定ファイルの読解・分類」であり、台帳との照合は行わない）。

#### (3) スクリプト2本の削除

| 削除したもの | 併せて削除 |
|---|---|
| `scripts/detect-dev-phase.sh` | `scripts/specs/detect-dev-phase.md`、`scripts/tests/test-detect-dev-phase.sh` |
| `scripts/guarantee-index-check.sh` | `scripts/specs/guarantee-index-check.md`、`scripts/tests/test-guarantee-index-check.sh` |

`claude-harness-run detect-dev-phase` / `claude-harness-run guarantee-index-check` を呼ぶ自動化は、ランチャーが対象を解決できず **exit 66**（`script not found`）で落ちる（stderr に `claude-harness-run: script not found: scripts/<名前>.sh` が出る）。

#### (4) `CLAUDE.md` のフェーズ宣言（`## 開発フェーズ`）の廃止

- `/init-project` は `## 開発フェーズ` 節を**生成しなくなった**（`CLAUDE.md.template` から削除）。フェーズの確認・確定の対話工程も無くなった。
- **プラグイン内のどこからもこの宣言を読まない。** 宣言が残っていても、`GDD期` と書かれていても、挙動は変わらない（→ 移行手順 (A)）。
- `scripts/analyze-project.sh` の出力 JSON から **`docs.guaranteesLedger` フィールドが消えた**（`docs` は `{docsDir, designDocs, adrDir}` の3キーになる）。この JSON を消費する自作スキルは該当キーの参照を外す。

#### (5) `scripts/quality-check-runner.sh` が `result: "skip"` / exit 3 を返す（**全プロジェクトに影響**）

`--lint` / `--typecheck` / `--test` が**すべて未指定（または空文字）**で、実行されたゲートが1つも無い実行は、これまで `result: "pass"` / exit 0 だった。**4.0.0 では `result: "skip"` / exit 3 を返す**（Issue #192）。

- **`skip` を `pass` に読み替えてはならない。**「1つも実行していない」は「全ゲート通過」ではない。フラグを渡し忘れた呼び出しが「品質チェック成功」と報告される経路を塞ぐための変更である。
- `fail`（exit 1）と区別しているのは、「検査して落ちた」と「検査していない」が呼び出し側で別の対応になるため。exit 3 でも **stdout には通常どおり JSON が出る**。
- `--auto-fix` はゲート数に数えない（`--auto-fix` だけの実行も `skip`）。
- **一部のゲートだけが skip の場合はこれまでどおり `pass`**（型チェックの無いプロジェクト等）。変わるのは「1つも実行していない」場合だけ。
- 仕様の正本: [`scripts/specs/quality-check-runner.md`](scripts/specs/quality-check-runner.md)

呼び出し側の既定挙動も更新済み: `/quality-check` は総合判定に `⊘ SKIP` を持ち、`/commit` は skip でもコミットを続行するが未検証である旨を報告に明記し、`/para-impl` は skip を `pass` として扱わず PR 本文と完了報告に明記する。

#### (6) `scripts/promotion-decision.sh` の `all-consistent` モードと `guaranteeCheck` の削除

- `promotion-decision.sh all-consistent` は**未知の mode**になった（exit 2 / `{"status":"error","error":"unknown mode"}`）。有効な mode は `ready-for-promotion` のみ。
- `ready-for-promotion` の入力から **`guaranteeCheck` キーが外れ、判定は6項から5項になった**（必須キーは `allMerged` / `criteria` / `qualityCheck` / `e2e` の4キー＋算出）。`guaranteeCheck` を含む入力を渡しても無視される。
- `scripts/lib/common.sh` の `GUARANTEE_ID_PATTERN`（保証 ID `G-{番号}-{枝番}` の書式）も削除した（唯一の利用者が `all-consistent` だったため）。`source` して参照している自作スクリプトは自前で定義する。
- `/promote-verify` の Step 5.5（保証整合チェック）と `skills/promote-verify/references/guarantee-consistency.md` は削除。昇格前検証パッケージから保証整合セクションが無くなる。

#### (7) 共通スキルからの GDD 分岐の削除

`/create-ticket`・`/define-feature`・`/para-impl`・`/quality-check`・`/promote-verify` から「開発フェーズの判定」と GDD 期の追加挙動が消えた。具体的には:

- **`/para-impl` の裁可ゲートが無くなった。** `guarantee:approved` ラベルの有無に関わらず Issue を実装する。`guarantee:proposed` / `guarantee:approved` ラベルはプラグインが読み書きしなくなる（GitHub 側に残っていても無害だが、意味を持たない）。
- **`/create-ticket` は Issue に保証節（`## 保証（Guarantees）`）・裁可ラベル・保証参照行を書かなくなった。** 実装チケットのヘッダから `保証: 親#{番号} の保証節参照` の行が消える。
- **`/define-feature` は機能仕様に `## 宣言予定の保証` 節を作らなくなった**（`templates/feature-spec.md` から削除）。
- `/create-adr promote`（機能仕様の退役時の ADR 昇格判定）から**保証台帳との突き合わせ工程が消えた**。委ね先の語彙は「Issue / 保証台帳 / コード」から「**Issue / コードとテスト**」になり、`要人間判定` の理由から「台帳未登録の公開面」「保証台帳読取不能」が無くなった。
- **`agents/feature-implementer` から Phase 2-5（保証整合確認）が消えた。** 維持する保証への抵触確認・新規宣言のテスト先行・台帳更新の同梱は行わない。停止条件は「クリティカル設計の逸脱検知」のみになり、保証逸脱による停止経路は無くなった。`agents/ticket-worker` への保証節ブロック（`【保証節（GDD期・裁可対象 Issue #{番号} より逐語転記）】`）の受け渡しも廃止。
- `docs/customization.md` の effort 対応表が `guarantee-auditor` / `guarantee-audit` から `surface-auditor` / `surface-audit` に変わった（オーバーライドで effort を指定している場合は名称を追随させる）。
- 削除された参照ファイル: `skills/create-ticket/references/guarantee-section.md`、`skills/define-feature/references/planned-guarantees.md`、`skills/para-impl/references/guarantee-gate.md`、`skills/promote-verify/references/guarantee-consistency.md`。

#### (8) `promotion-decision.sh`: 品質ゲートが1つも実行されていない場合は常にブロックする（**全プロジェクトに影響**）

`ready-for-promotion` の判定式から **`qualityCheck.skipped === true` を許可条件から外した**。実行されたゲートが1つも無い状態は、理由が何であれ `readyForPromotion: false` になる。

| 入力の `qualityCheck` | 3.6.0 まで | 4.0.0 |
|---|---|---|
| `{"skipped": true, "reason": "..."}` | **`true`**（blockers 空） | **`false`** / `blockers: ["quality_not_verified"]` |
| `{"skipped": false, "result": "skip"}` | `false` / `["quality_not_pass"]` | `false` / **`["quality_not_verified"]`**（コードが変わった） |
| `{"result": "pass"}` | `true` | `true`（変更なし） |
| `{"result": "fail"}` | `false` / `["quality_not_pass"]` | 変更なし |

- **なぜ**: `/promote-verify` は「lint/typecheck/test のいずれも特定できなかった場合は `skipped: true` にする」と指示しており、**検査コマンドを特定できなかっただけで、何も検証していない変更が昇格可になっていた**。しかもこの経路は `quality-check-runner` を**呼ばない**ため、(5) で入れた `result: "skip"` / exit 3 の安全網が構造的に届かなかった。
- **「コマンドが存在しない」と「特定できなかった」を区別しない**。`readyForPromotion` は最終ゲートではなくその先に人間承認があるため、ブロックしても人間が状況を見て承認できる（fail-closed の方が安い）。
- **`blockers` の語彙に `quality_not_verified` が増えた**（19 → 20 語）。「検査していない」と「検査して落ちた（`quality_not_pass`）」を分ける。分岐している呼び出し側は追加が必要。
- **一部のゲートだけが未実行の場合は従来どおり `pass`**。`quality-check-runner` は1つも実行していないときだけ `result: "skip"` を返す（→ (5)）。ブロックするのはその場合だけである。
- **E2E（`e2e.skipped`）は変更なし**。スキップは許可条件のまま——E2E が無いプロジェクトは珍しくないため、非対称は意図したもの。
- `/promote-verify` 側も追随済み: 検査コマンドを特定できなかった場合は `{ skipped: false, result: 'skip', reason: "..." }` を渡す（**理由は `reason` に残るが、判定はブロックされる**）。

### 追加・変更（破壊的でないもの）

- **受入基準の粒度規約（1基準 = 1主張 = 1検証）**を既定フローへ移植した（[`docs/ai-driven-development-strategy.md` 4.5](docs/ai-driven-development-strategy.md)）。GDD の運用で得た知見を台帳用語から独立させたもの。`/define-feature` と `spec-critic` に配送済みで、**新たに書く受入基準に前向きに適用**する（既存の一括再分割は求めない）。
- `docs/ai-driven-development-strategy.md` の既定フロー節（4.4）が「機能仕様は保守する。ただし正しさは担保しない」を明文化し、**機能仕様の退役手順（ADR 昇格判定 → 削除 → 被参照の掃引）の正本**になった。GDD レジームを記述していた 5 章が削除され、旧 6 章「リスクと対策」が **5 章へ繰り上がっている**（外部から章節番号で参照している場合は要確認）。
- `docs/gdd-design-draft.md` を削除。
- **ランチャー導入スニペットの解決順を修正**（`README.md` / `docs/getting-started.md` / `docs/script-launcher.md`）。最大バージョンを先に選んでから実体を確認していたため、**最新エントリの実体が消えていると有効な旧候補を飛ばして解決に失敗**していた（`installed_plugins.json` に残ったまま cache ディレクトリが消えた場合に発生。実測で再現）。`bin/claude-harness-run` と同じく**候補を検証してからバージョン降順に最初の1件を採る**形にした（ランチャー本体の挙動は元から正しく、変更していない）。
- **`retirement-sweep` が変更履歴（`CHANGELOG.md`）を除外するようになった**（`--changelog <path>` で差し替え可。既定 `CHANGELOG.md`）。破壊的変更節の「`<path>` を削除した」は**削除された事実の記録**であって被参照ではなく、除外しないと**削除した PR 自身が恒久的な `fail` の原因を作る**（「参照 0 件」を exit code で判定するという目的が成立しなくなる）。ADR の出所記録を `--adr-dir` で除外しているのと同じ扱い。
  - 出力 JSON に **`excluded_files`** を追加した（`excluded_dirs` は従来どおり。除外集合の全体は両者の和）。既存フィールドの意味・名前は変えていない。
  - **除外したヒットは捨てず `excluded` に入り `counts.excluded` に数える**（stderr にも件数を出す）。掃引の範囲は目視できる。
  - **除外は無効化できない**（`--changelog ""` は exit 2。`--adr-dir` と同じ規定）。また**ディレクトリを受け付けない**（単一ファイルの完全一致。木ごと外せる形にすると、設けないと決めた汎用 `--exclude` と同じになる）。
  - **影響**: 変更履歴にしかヒットが無かったリポジトリは `status` が `fail` → `pass`（exit 1 → 0）に変わる。CI で exit code を見ている場合は結果が変わりうる。

### 移行手順

GDD を使っていなかったプロジェクトは **(C) と (D)** を確認すればよい（(A)(B)(E) は該当する対象が存在しない）。GDD 期で運用していたプロジェクトは (A)〜(E) を順に行う。実装コード・テストへの変更は**一切不要**である（GDD の機構は駆動文書・Issue・スキル手順の層にあり、プロダクションコードに触れていない）。

#### (A) `CLAUDE.md` の `## 開発フェーズ` 節を削除する

```bash
# 該当箇所の確認
grep -n -A4 '^## 開発フェーズ' CLAUDE.md
```

見出しと、その下の `- **フェーズ**: ...` / `- 駆動文書: ...` の行、および直前の HTML コメント（`<!-- 値は SDD期 / GDD期 の2値。... -->`）をまとめて削除する。次の見出し（`## 開発原則` 等）は残す。

**これで SDD へ戻る。** 正確には、**4.0.0 はこの宣言をどこからも読まないため、残したままでも挙動は SDD 相当になる**。それでも削除を推奨するのは、`GDD期` と書かれた節が残ると人間と後続エージェントが「台帳運用中」と誤読し、存在しない裁可・索引ゲートを前提に判断するため。削除は編集1回で完結し、他のファイルへの波及は無い。

#### (B) `docs/guarantees.md`（保証台帳）を処理する

**4.0.0 のプラグインはこのファイルを一切読まない。** `analyze-project.sh` は存在を報告しなくなり、`designDocs`（`/init-project` が「整備済みドキュメント」として扱う一覧）にも元から含まれない（名前パターンに合致しないため）。したがって:

- **削除してよい**（推奨）。台帳は非権威になったため、残すとエージェントの Glob/Grep が拾って「守ると約束された振る舞いの一覧」として読む余地が残る。既定フローでは**コードとテストが正**であり、台帳はその二重管理になる。
- **残してもプラグインの挙動は変わらない。** 履歴として保存したい場合は、ファイル冒頭に「**非権威・4.0.0 以降どの機構からも参照されない履歴文書**」と明記する。
- 台帳にしか書かれていない**恒常的な設計決定**がある場合は、削除の前に ADR へ昇格させる（`/create-adr promote` は機能仕様向けの判定モードなので、台帳については `/create-adr <テーマ>` で個別に記録する）。
- 削除する場合は、**被参照の掃引まで行う**（`claude-harness-run retirement-sweep "docs/guarantees.md"`）。仕様は [`scripts/specs/retirement-sweep.md`](scripts/specs/retirement-sweep.md)。

#### (C) 自動化・定期実行の宣言を更新する

**`/guarantee-audit` を定期実行に宣言しているワークスペースは、その宣言が無効になる。** claude-flywheel の `cadence.json`（監査ジョブの宣言）で `/guarantee-audit drift` などを指定している場合、スキルが存在しないため実行できない。

- **これはワークスペース側（claude-flywheel）の設定であり、本プラグインからは直せない。** 導入先で手当てする必要がある。
- 置き換え先は `/surface-audit`（引数なし）。ただし **`drift`（台帳と実態の乖離検出）と `/surface-audit`（テスト未担保の公開面の検出）は別の診断**であり、同じ出力にはならない。定期実行の目的が「台帳の鮮度維持」だったのなら、その目的自体が無くなっている。
- 同様に、`detect-dev-phase` / `guarantee-index-check` を CI・スクリプトから呼んでいる箇所は削除する。

#### (D) `quality-check-runner.sh` を直接呼ぶ自動化の exit code 判定を直す

```bash
# 4.0.0 以降（ランチャー経由でも exit code はそのまま伝播する）
# 終了コードは「裸で実行して次行で $? を読む」形では取れない。CI が set -e を
# 有効にしていると、非0 終了の時点でシェルが終了し case へ到達しないため。
# `|| status=$?` で受けると errexit が発動せず、4系統すべてを分岐できる。
status=0                     # 成功時は `||` 側が走らないので初期化が要る
claude-harness-run quality-check-runner --lint "..." --typecheck "..." --test "..." || status=$?
case "$status" in
  0) ;;                                             # pass
  1) echo "品質ゲート失敗、または CLI 引数不正" ;;  # gates.*.status を見て原因を提示
  2) echo "jq 不在" ;;                              # stdout に JSON は出ない
  3) echo "未検証（ゲートが1つも実行されていない）" ;;  # pass に読み替えない
esac
```

- **CLI 引数不正（未知フラグ・値欠落・`--lint`/`--typecheck`/`--test` の重複指定）は exit 1** であり、exit 2 は jq 不在のみ。`gates.*.status` に `fail` が1つも無いのに exit 1 なら引数不正を疑う。
- `if runner; then ok; fi` のような真偽だけの判定は、exit 3 を「失敗」側へ落とす。これは安全側の挙動なので急ぎの修正は要らないが、`fail` と `skip` を区別して報告するのが正しい対応。

#### (E) `promotion-decision.sh` を直接呼ぶ自動化を直す

- `all-consistent` モードの呼び出しを削除する（呼ぶと exit 2）。
- `ready-for-promotion` へ渡す JSON から `guaranteeCheck` キーを外す（残っていても無視されるが、材料を揃える側の手順から落とす）。
- **`qualityCheck` に `skipped: true` を渡している箇所を直す**（→ (8)）。検査コマンドを特定できなかった場合は `{ "skipped": false, "result": "skip", "reason": "..." }` を渡す——**理由は `reason` に残るが判定はブロックされる**。`skipped: true` のままだと `quality_not_verified` でブロックされ、`readyForPromotion` は `false` になる。
- `blockers` を読んで分岐している場合は **`quality_not_verified` を追加**する（`quality_not_pass` とは別状態。「検査していない」と「検査して落ちた」で対応が違う）。

### 変わらないもの

- 実装コード・テスト・E2E に対する変更は不要（上記のとおり GDD は駆動文書とスキル手順の層だけに存在した）。
- `/tdd-impl`・`/create-e2e`・`/explain-e2e`・`/demo`・`/pr-review-respond`・`/pr-merge`・`/self-review`・`/reduce-debt`・`/init-devcontainer` の挙動に変更は無い。
- ブランチ戦略・承認ゲート（本番影響ベース）・統合ブランチ方式は変更なし。
