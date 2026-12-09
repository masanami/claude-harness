# runtime/（harness CLI・開発中）

`harness` は claude-harness の headless workflow runtime。設計は [`docs/harness-runtime-design.md`](../docs/harness-runtime-design.md)（Issue #201）が正本。このディレクトリはプラグインの配布物（`plugin/`）の外にある。CLI はプラグインとは別に、GitHub Releases のバイナリで配る（§6.4。下の「導入」「リリース」）。

## 現在の範囲（PR-2・Issue #259 ＋ PR-3・Issue #261 ＋ PR-4・Issue #269 ＋ PR-6・Issue #275 ＋ Issue #288 ＋ Issue #315）

- ワークフロー定義（式を持たない YAML・§3.1〜§3.3）の読み込みと `harness validate`（§6.3）
- イベントログ（`events.jsonl` が正本）と状態の畳み込み（`state.json`）・状態の置き場（§4・§4.6）
- ステップ種類は `command`・`llm`・`gate`・`select`・`workspace`・`pull-request`（`fanout`・`plan-parallel` は PR-5 とともに見送った。設計文書 §11.3・§11.4）
- 同梱のワークフロー `ticket`（1 チケットの実装フロー。§3.4）と `reflect`（すでにある PR を既定ブランチへ上げる依頼。下の「`reflect`」）。shadow run（§8 C3 の段階 A）の手順と指標の取り方は [`docs/harness-runtime-shadow.md`](../docs/harness-runtime-shadow.md)
- unit の累計予算と費用の fail-closed（§4.3）・ラウンド（ゲートとゲートの間。§4.2）
- `run` / `status [--json]` / `runs [--json]` / `resume` / `approve` / `cancel`（§5.1）
- runner が落ちて running のまま残ったステップ実行は、次の `status` / `resume` で `interrupted` になり、unit は組み込みの `interrupted` ゲートで止まる（§4.5。自動で再実行しない）。ステップの間で runner が落ちた unit も同じゲートで止まる（#347）
- ゲートの解決に、通した中身の識別を添えられる（Issue #392。#388 の S3-2）: `resume`・`contract resume` の `--approved-ref SHA`（`approve` には無い）。`gate_resolved` に `approved_ref`（空なら出さない）として残り、input 型のゲートから出る `goto` の `with` で `$gate.approved_ref`（添えなければ空の文字列。`--note` は求めない）として次の段へ渡せる。ゲートへの遷移 `{ gate: <id>, detail: <参照> }` の `detail` は、開いたゲートの `waiting[].detail`・契約の `requested_action.text` と `summary` に出る。`goto` の `interrupted: { fail: <理由> }` を書いた遷移で始まるラウンドは、runner が居なくなったら `interrupted` ゲートで待たず、その理由で失敗で終わる（`status`・`resume` が記録する。runner を起動できなかった `contract resume` はその場で `failed` を返す）。いずれも使わなければ今までと同じ動き
- レビュー待ちの間に外から push されても、`status`（`contract status` も）が PR の先頭を取り直す（Issue #395。#388 の S3-5）: ゲートの任意のキー `refresh: pr-head`（input 型にだけ。`ticket` では `review`）を書いたゲートで待っている unit について、`gh pr view <n> --json headRefOid` で先頭を読み、記録と違えば `workspace` イベント（`action: head`）を足してから出力する。契約の `commit` はこの新しい先頭になる。`gh` が読めなければ何も書かず（標準エラーに理由）、記録のまま出す。印の無いゲートでは `gh` を呼ばない。読んでいる間にゲートが解かれた・解かれて同じゲートへ戻った（`opened_at` が違う）ときは書かない。使わない実行の動きは変わらない
- 切り離した run（Issue #347。下の「切り離した run」）: `run --detach` と `contract start` は、run を進めるプロセスを新しいセッションへ切り離して起動し、すぐ戻る。再開も同じ形にできる（Issue #359）: `resume --detach`・`approve --detach`、`contract resume` は常に
- 定義とスクリプトのバイナリへの埋め込みと展開（§6.5 の S1）・`setup`・`version`・版の照合（§7.3。N3 を含む）・リリース用の GitHub Actions（§6.4）
- 衝突の予測だけを返す読み取り専用の口 `predict-conflicts`（§5.4.1。下の「衝突の予測」）
- 定義の上書きの段 1（数値のキー・2 層の置き場・run の記録と `resume`。Issue #312）と段 2（宣言した遷移の付け替えと外せないゲート。Issue #313）。下の「定義の上書き」
- ワークフローの形を出す読み取り専用のコマンド `graph`（[`docs/harness-runtime-visualization.md`](../docs/harness-runtime-visualization.md) の段 1 と段 2。下の「ワークフローの形」）
- `ticket` の品質ゲートのステップ `quality`（PR を作る前に、push するコミットに対して品質ゲートを機械で回す。Issue #326。下の「品質ゲートのステップ」）

## 構成

| パス | 中身 |
| --- | --- |
| `cmd/harness/` | エントリポイント |
| `internal/workflow/` | YAML の文法（許可リスト）と静的検証 |
| `internal/runstate/` | イベント・畳み込み・run ディレクトリ（追記・原子的な `state.json`・mkdir ロック） |
| `internal/engine/` | 状態機械・`command` / `llm` 種類の実行・ゲートの解決（resume / approve）・中断の検出 |
| `internal/statedir/` | 状態の置き場の決定（L2）と、埋め込んだ定義の展開先の決定 |
| `internal/bundle/` | 埋め込んだ定義・スクリプト（`files/` は `make bundle` が作る写し）と、版ごとのディレクトリへの展開 |
| `internal/version/` | CLI の版・対応するプラグイン版の範囲・読めるワークフロースキーマ版 |
| `internal/graph/` | ワークフローの形（節点と辺の一覧・`harness.workflow-graph/v1`）とそのテキスト表示（`graph`） |
| `internal/cli/` | コマンドの面（approve の TTY 判定・`setup`・`version` を含む） |
| `internal/qualitygate/` | ルートの `Makefile` の検査（go が無ければ失敗すること） |
| `workflows/` | ワークフロー定義（`schemas/` は出力の JSON Schema、`prompts/` は `llm` のプロンプト、`scripts/` は runtime が持つスクリプト） |

## 導入

1. GitHub Releases のタグ `runtime/vX.Y.Z` から、OS・アーキテクチャに合うアーカイブを取り、`checksums.txt` で確かめてから `harness` を PATH の通った場所へ置く。

   ```bash
   v=X.Y.Z; a=darwin_arm64                     # darwin_amd64・linux_amd64・linux_arm64
   gh release download "runtime/v$v" -R masanami/claude-harness -p "harness_${v}_${a}.tar.gz" -p checksums.txt
   grep "harness_${v}_${a}.tar.gz" checksums.txt | shasum -a 256 -c -
   tar -xzf "harness_${v}_${a}.tar.gz" && install -m 0755 harness "$HOME/.local/bin/harness"
   ```

2. `harness setup` でプラグインを整える（`claude plugin marketplace add masanami/claude-harness` と `claude plugin install claude-harness@masanami-harness` を、済んでいなければ呼ぶ。`--scope user|project|local`・`--marketplace <登録元>` を渡せる）。導入済みのプラグインの版が CLI の対応範囲外なら、どちらを更新すべきかを表示して終了コード 5 で終わる（更新はしない）。
3. `harness version` で CLI の版・対応するプラグイン版の範囲・読めるスキーマ版・定義の展開先を確かめる。

- `go install github.com/masanami/claude-harness/runtime/cmd/harness@runtime/vX.Y.Z` でも入るが、**そのバイナリは定義とスクリプトを持たない**（`go:embed` はモジュールの外の `plugin/scripts` を指せず、埋め込む写しは `make bundle` がビルドの前に作るため。`--workflow-dir` / `--scripts-dir` が要る）。自動更新は持たない。

## 定義とスクリプトの置き場（S1）

- リリースのバイナリは `runtime/workflows/`・`plugin/scripts/`（`tests/` を除く）・`plugin/agents/` を埋め込んでいる（`agents/` は `validate` が `agent:` の参照先を確かめるためだけに使う。子の `claude -p` はインストール済みのプラグインから解決する）。
- 初回の `run` / `validate` で `<data>/runtime/<CLI の版>/` へ展開して使う。`<data>` は `$HARNESS_DATA_DIR`、無ければ `$XDG_DATA_HOME/claude-harness`、無ければ `~/.local/share/claude-harness`。展開したファイルは読み取り専用で、印（`.bundle-sha256`）の中身が違うディレクトリは上書きせずに止まる。版を持たないビルドは `dev-<中身の sha256 の先頭 12 桁>` に展開する。
- `--workflow-dir` / `--scripts-dir`（開発用）を渡せばそちらを使う。埋め込んでいないバイナリは、作業ツリーの中なら作業ツリーの `runtime/workflows`・`plugin/scripts` を探して使い、外なら 2 つのフラグを求めて止まる。

## 定義の上書き（Issue #309 の段 1・#312 と段 2・#313。設計は [docs/harness-runtime-overrides.md](../docs/harness-runtime-overrides.md)）

定義を丸ごと写さずに、数値と、元の定義が宣言した遷移先だけを小さな YAML で変えられる。上書きの置き場は 2 か所で、元の定義（埋め込みか `--workflow-dir`）→ リポジトリ → 引数の順に重ね、キーごとに後ろの層が勝つ。

- 層 1（リポジトリ）: 作業ディレクトリから上へ探した git の最上位（`.git` を持つディレクトリ）の `.claude-harness/overrides/<ワークフローの id>.yaml`。在れば読み、無ければ飛ばす。
- 層 2（引数）: `run`・`contract start`・`validate` の `--override <ファイル>`（1 つだけ）。ファイルが無ければ止まる。`validate` では、そのファイルの `workflow` が指す定義にだけ重ねる。

```yaml
schema: harness.workflow-override/v1
workflow: ticket                       # 元の定義の id と一致しなければ拒否する
limits: { budget_usd: 100 }            # limits の全項目（元の定義に在る名前だけ。整数の limit は整数、budget_usd は正の金額）
steps: { implement: { budget_usd: 60, timeout: 3h } }   # llm の budget_usd・timeout、command の timeout
```

- 遷移は、元の定義がトップレベルの `overridable.routes` に `<ステップ id>.<outcome>: [候補...]` と宣言したものだけ、候補のステップ id 1 つへ付け替えられる（§5.2）。同梱の `ticket` が宣言するのは `merge-route.integration: [merge, human-merge]`（統合ブランチ宛も人のマージ）、`e2e-route.no: [quality, e2e, publish]`（E2E 不要の判断でも E2E を書く。`publish` は品質ゲートの省略）、`e2e.pass: [quality, publish]`（`publish` は品質ゲートの省略）、`respond.pushed: [quality, ci]`（`ci` は品質ゲートの省略）と、`overridable.skips: [quality]` だけ（下の「品質ゲートのステップ」）。上書きは `steps: { merge-route: { on: { integration: human-merge } } }` の形で書く。人のゲート・人のゲートへ入る遷移を持つステップ・`fail` へ入る遷移を持つステップを迂回する候補は拒否する（§6.2 の規則 6）。`fail` へ落ちうるステップを省いてよいときは、元の定義が `overridable.skips: [<ステップ id>]` に挙げる。
- 人のゲート（`decider: human`）のキーは書けず、人のゲートへ向かう遷移と `fail` で終わる遷移は宣言も上書きもできない。付け替えで人のゲートが到達できなくなる上書きも拒否する。どれもゲートの名前ではなく `decider: human` という性質で決まる（§6.2 の規則 1〜3）。`--workflow-dir` の定義の差し替えはこの規則の外にある（開発用。§6.3）。
- それ以外のキー（`prompt`・`agent`・`decider`、宣言の無い `on` 等）は「上書きできない」、元の文法に無いキーは「未知」として、`validate`・`run` が拒否する（§5.3）。
- `validate` は ok の行の後に、読んだ上書き（`override <層> <パス>`）と効いた値（`changes:` の下に `<キー>: <元の値> -> <効いた値> (<層>)`）を出す。付け替えでだけ到達できなくなったステップは誤りにせず `skipped_steps: <id>, ...` の行に出す（§6.2 の規則 5）。
- run は `run_started` の `workflow` に、上書きの出どころと sha256（`overrides`）・効いた値（`changes`）・上書き後の定義のハッシュ（`effective_hash`）・付け替えで到達できなくなったステップ（`skipped_steps`。無ければ出さない）を記録し、上書きのファイルを run ディレクトリの `overrides/1-repo.yaml`・`overrides/2-arg.yaml` へ写す。`workflow.hash` は元の定義の YAML の sha256 のまま。上書きの無い run の記録は従来と同じ形。`status --json`（と同じ JSON を出す `run`・`resume`・`approve`・`cancel`）は `workflow` の下に `overrides`・`changes`・`skipped_steps` を出す。上書きの無い run と、上書きを記録する前の版で始めた run では 3 つとも空の配列。`effective_hash` は出さない。`harness contract status` の出力（接続契約 v1）は変わらない。
- `resume` は元の上書きのファイルではなく写しを読んで定義を組み立て直す。写しの sha256 が開始時と違えば止まる。上書き後の定義のハッシュが開始時と違えば（CLI の重ね方が変わった）、終了コード 5 で開始時の版での `resume` か `cancel` を案内する（§7.2）。

## 品質ゲートのステップ（`quality`。Issue #326）

`ticket` は、E2E の後・PR の作成（`publish`）の前と、レビュー対応（`respond`）の push の後（`respond → quality → publish → ci`。#339）に、品質ゲートを機械で回す `command` のステップ `quality`（`workflows/scripts/quality-gate.sh`）を通る。品質ゲートの根拠を子（LLM）の申告ではなく run の記録にするためで、呼び出し側は記録の `commit_sha` と**実際の PR の head**（`gh pr view <番号> --json headRefOid`）を照合し、一致すれば PR の head で品質ゲートを回し直さずに済む。`units[].workspace.head_sha_by_round` とは照合しない（これを書くのは `publish` だけで、`quality` を省く上書きでは `respond` の後に `publish` を通らず更新されないため）。PR が既にあるとき `publish` は push だけをして `updated` を返し、PR 本文には触らない。run の外で push された head は `quality` を通らないので、食い違ったら、その head には機械の品質ゲートの記録が無い。

- コマンドはリポジトリの宣言 `.claude-harness/quality-gate.json` から読む。形は `{"lint": "<コマンド>", "typecheck": "<コマンド>", "test": "<コマンド>"}`（どれも省略可）で、値は `plugin/scripts/quality-check-runner.sh` と同じ約束（シェルを介さない・`plugin/scripts/config/command-allowlist.txt` に載った実行系だけ）。このリポジトリでは `{"test": "make check"}`。
- ゲートを下のディレクトリで実行するときは、ゲートの値を `{"cmd": "<コマンド>", "dir": "<ディレクトリ>"}` にするか、最上位に既定の `"dir"` を置く（ゲートの `dir` が優先。#436）。例: `{"dir": "web", "lint": "npm run lint", "test": {"cmd": "go test ./...", "dir": "api"}}`。`dir` はリポジトリのルートからの相対パスで、`..` の成分・絶対パス・`~`・空・実在しないディレクトリ・シンボリックリンクを解決するとリポジトリの外へ出るものは、どのゲートも実行せずに `undeclared` で止まる（`message` に理由）。`dir` は実行場所を変えるだけで、コマンドの約束（シェルを介さない・一覧に照らす）は変わらない。どちらの `dir` も無いゲートは今までどおりルートで実行する。home の宣言（#433）でも同じ形が使える。
- 宣言は PR の宛先（`origin/<base>`。ステップの中で取り直す）から読み、作業ツリーからは読まない。実装した子が同じ PR の中で宣言のコマンドを差し替えてゲートを弱められないようにするためで、宣言を足す PR 自身ではその宣言は効かない（先に宛先へ入れる）。守れるのはコマンドの差し替えまでで、コマンドの中身（`Makefile` のターゲット・`package.json` の scripts 等）は PR の版で動く。また、`quality` を省く上書き（層 1 の `.claude-harness/overrides/ticket.yaml`）は宛先からではなく run を始めたディレクトリの git の最上位から読むので、`--worktree` で作業ツリーの中から始める経路では、前の run の子が作業ブランチにコミットした上書きで、次の run の `quality` が省かれうる。
- 実行の前に作業ツリーに未コミットの変更が無いことを、実行の後に HEAD と作業ツリーが変わっていないことを確かめる（`--auto-fix` は渡さない）。どちらかが崩れたら結果をコミットのものとして記録せず `step_error` で止まる。
- `respond` の後も同じ確かめが効くので、`respond` が未コミットの変更を残すと `step_error` で止まる。
- outcome（`result`）は `pass`（`publish` へ）・`fail`（落ちたゲートの出力の末尾 4000 バイトを `fix` へ渡す。`limits.rework` を E2E・CI の差し戻しと共有し、尽きたら `quality_gate_red`）・`undeclared`（宣言が無い・形が違う・ゲートが 1 つも走らない・コマンドの形が拒否された。`quality_gate_undeclared` で止まり、`message` に「宣言を置くか、上書きで省く」を載せる）。
- 宛先に宣言が無いときだけ、利用者の home の宣言を読む（下の「宣言を利用者の home に置く」。#433）。
- 結果は `status --json` の `units[].outputs.quality` に残る（`result`・`commit_sha`・`base`・`declaration`〔`source`（`base`・`home`・`none`）・`path`（`home` なら絶対パス）・`ref`・探した版の `commit`・`sha256`〕・`gates`〔runner の出力。ゲートごとの `dir` に実行したディレクトリ（ルートなら `.`、実行しないゲートは `null`）が残る〕・`failure_excerpt`・`message`）。PR 本文には載せない。
- `commit` は `/commit`（safety net の `/quality-check` を含む）を使わず、git で直接 Conventional Commits の形でコミットする（品質ゲートを二重に回さない）。`.gitignore` に入っていないコミット対象外のファイルが残っていると、コミットせずに `fail: commit` で止まり、`outputs.commit.summary` に「含めてよいか、消してよいか」の問いを載せる。
- pre-commit 等で同じゲートが既に回るリポジトリは、リポジトリの上書きで `quality` を省ける。`quality` へ入る 3 本を **3 行そろえて** 付け替える（`e2e-route.no`・`e2e.pass` は `publish` へ、`respond.pushed` は `ci` へ）。省いたことは `validate` と `status --json` の `skipped_steps`、`harness graph` の `skipped` に出る。一部の行だけ書くと、付け替えた側の経路（例: `e2e-route.no: publish` だけなら、E2E 不要の run すべて）では `quality` を通らずに進むが、残った経路では通るので `skipped_steps` にも `skipped` にも出ず、`changes` にだけ出る。#339 より前の 2 行のままだと `respond` の push の後に `quality` を通り、宣言が無ければ `quality_gate_undeclared` で止まるので、3 行目を足す。

```yaml
# .claude-harness/overrides/ticket.yaml
schema: harness.workflow-override/v1
workflow: ticket
steps:
  e2e-route: { on: { no: publish } }
  e2e: { on: { pass: publish } }
  respond: { on: { pushed: ci } }
```

## CI の運用の宣言（`.claude-harness/ci.json`。Issue #363）

CI を「PR の push のたびに走らせる」か「既定ブランチへのマージの後だけ走らせる」かを、リポジトリごとに宣言で選べる。既定は push のたび（今までどおり）。「マージの後だけ」は、委譲の子が push の前に手元で品質ゲート（上の `quality`）を通しているリポジトリで、PR ごとに同じ検査を CI でもう一度回して待つ時間（CI の時間×push の回数）を省くためのもの。

- 形は `{"trigger": "per-push" | "after-merge"}`（キーはこの 1 つ）。
  - `per-push`: push のたびに CI が走る。`ticket` の `ci` の段は CI の結果を待つ（チェックが 1 件も出ないまま約 2 分続けば「CI 無し」〔`none`〕と確定する。#341）。
  - `after-merge`: PR では CI が走らず、既定ブランチへのマージの後（既定ブランチへの push）だけ走る。`ticket` の `ci` の段は CI を待たず（ポーリングも、約 2 分の `none` の確定もしない）、PR の存在だけを確かめて `ci: skipped` で `review` へ進む。`skipped` は `none` とは別の値で、`status --json` の `units[].outputs.ci.ci` と round の記録（`ci:skipped`）で見分けられる。
- ファイルが無い・`trigger` キーが無いときは `per-push`。JSON として読めない・オブジェクト 1 つでない・`trigger` が文字列でない・知らない値（`before-merge` も受け付けず、知らない値として扱う）のときは、警告（stderr の `Warning:` の 1 行）を出して `per-push` として扱う。CI を待たない側（`after-merge`）へは、正しく宣言したときだけ倒す。`trigger` 以外のキーは無視する。
- 宣言は品質ゲートの宣言と同じく、作業ブランチではなく PR の宛先（`origin/<base>`。読むたびに origin から取り直す。取れなければ警告を出して `per-push`）から読む。同じ PR の中で宣言を書き換えて CI の待ちを飛ばせないようにするためで、宣言を足す PR 自身ではその宣言は効かない（先に宛先へ入れる）。
- 宛先に宣言が無いときだけ、利用者の home の宣言を読む（下の「宣言を利用者の home に置く」。#433）。
- 読み手は `plugin/scripts/ci-trigger.sh --base <宛先>` で、`ticket` の `ci` の段（`workflows/scripts/ci-wait-pr.sh` に `base` を渡す）が使う。出力の定義は `plugin/scripts/specs/ci-trigger.md`。

### `/pr-merge` の動きは宣言で変わらない

`/pr-merge` はこの宣言を読まない。`after-merge` のリポジトリでも、既定ブランチ宛て・統合ブランチ宛て（`ticket` の `merge` の段が `/pr-merge` でマージする）のどちらも、今までどおりの即時マージ（`gh pr merge --squash --delete-branch`）でマージする。

- `after-merge` のリポジトリでは PR に CI が走らず、既定ブランチの保護にも必須チェックを置かない（下の 2）。マージを待たせる条件が無いので、即時マージで通る。
- 本番ゲート（既定ブランチ宛ての人間の承認）・統合ブランチゲートの扱いも変わらない。

### この運用にするときにリポジトリの側で行うこと

宣言を置くだけでは CI の起動条件は変わらない。`{"trigger": "after-merge"}` を既定ブランチ（統合ブランチ方式なら統合ブランチにも。宣言は PR の宛先から読む）へ入れるときに、次をそろえる。

1. CI のワークフロー（例: `.github/workflows/ci.yml`）の起動を、既定ブランチへの push だけにする（例: `on: push: branches: [main]`。手で回したいときは `workflow_dispatch` を足す）。`pull_request` の起動は外す。
2. 既定ブランチの保護（branch protection・ruleset）の必須チェック（required status checks）を外す。PR に CI が走らないので、残すと必須チェックがそろわず PR がマージできない。
3. Linux 固有の不具合（手元の品質ゲートを macOS 等で回しているとき）と、他の PR と合わさった状態の不具合は、PR の段では見つからず、マージの後の既定ブランチの CI で見つかる。CI が落ちたら既定ブランチを直す PR を出す運用にする。

## 宣言を利用者の home に置く（Issue #433）

自分以外のリポジトリ（他人のもの・仕事のもの）で、ハーネスのための宣言をリポジトリにコミットせずに使えるようにする。品質ゲートの宣言（`quality-gate.json`）・CI の運用の宣言（`ci.json`）・上げる前のゲートの宣言（`promotion-gate.json`。このリポジトリの同梱の定義は読まない。flywheel の組み込みの `reflect` が読む）の 3 つで、読み方は `plugin/scripts/lib/declarations.sh` の 1 つにそろえている。

- **置き場**: `~/.claude-harness/repos/<owner>/<repo>/<宣言のファイル名>`（例: `~/.claude-harness/repos/acme/widget/quality-gate.json`）。根（`~/.claude-harness/repos`）は環境変数 `HARNESS_HOME_DECLARATIONS_DIR`（絶対パス）で差し替えられる。`<owner>/<repo>` は `origin` の URL（`git config remote.origin.url`。`insteadOf` で書き換える前の値）から求める。`https://github.com/<owner>/<repo>(.git)`・`ssh://git@<host>/<owner>/<repo>.git`・`git@<host>:<owner>/<repo>.git` の形を読み、求められない URL（ローカルのパス等）のリポジトリでは home を見ない。
- **優先順**: PR の宛先（`origin/<base>`）の `.claude-harness/<名前>` → 宛先に**無いときだけ** home。宛先にあれば宛先だけを使う（今までと同じ動き。home は読まない）。宛先を取得できないときは home も読まない（無いと分からないため）。中身の形・壊れた宣言の扱いは、どこから読んでも同じ。
- **記録**: `declaration` に `source`（`base`・`home`・`none`〔どちらにも無い〕）を足した。`home` のときは `path` が home のファイルの絶対パス、`sha256` がその中身の sha256。宛先から読んだときの形は今までどおりで、`source` が増えただけ。
- **守り方**: 実装の子（LLM）が run の途中で home の宣言を書き換えてゲートを弱められないように、run を始めるとき（子が動く前）に、home の 3 つの宣言の在る・無いと sha256 を run ディレクトリの `declarations/home.json` に控える（`bash plugin/scripts/lib/declarations.sh snapshot`）。宣言を読む段は、home を見るたびに控えと照らし、中身が変わった・現れた・消えたら、その宣言を使わずに止まる（`quality` は `step_error`。`ci` は per-push に倒さずに `step_error`）。変えた宣言を使うには新しい run を始める。控えの無い run（この仕組みより前の版で始めた run）は、最初に home を見たときに控える。`HARNESS_RUN_DIR` の無い直接の呼び出し（runtime の外）では照らさない。
- 守れないこと: run を始める前の書き換えと、run ディレクトリの控えそのものの書き換え（run の記録と同じ扱い）は防がない。宛先の宣言と同じく、宣言が指すコマンドの中身（`Makefile` 等）は PR の版で動く。

## 版の照合（§7.3）

- CLI は独立した semver（タグ `runtime/vX.Y.Z`）。対応するプラグイン版の範囲（現在 `>=4.9.0 <6.0.0`。上限は薄い `/impl` を載せるプラグイン 5.x を受けるため。#299）と、読めるワークフロースキーマ版（`harness.workflow/v1`）を内蔵する。
- 呼び出し元（薄いスキル）は自分のプラグイン版を環境変数 `HARNESS_PLUGIN_VERSION` で渡す。設定されていれば `run`・`resume`・`approve`（`contract start`・`contract resume` を含む）は何もする前に照合し、範囲外なら更新すべき側（プラグイン／CLI）を標準エラーに出して終了コード 5 で終わる。設定されていなければ照合しない（スキルを通さない起動）。
- run は開始時の CLI の版（`cli_version`）と、定義を埋め込みから読んだか（`embedded`）を記録する。ゲートで待っている run を CLI の更新後に `resume` すると、**開始時の版の展開ディレクトリの定義・スクリプトで続ける**（N3。新しい版の定義には切り替えない）。そのディレクトリが無い・スキーマ版を読めない・この CLI が定義を読み込めない場合は、状態を変えずに終了コード 5 で止まり、「開始時の版の harness で `resume` する」か「`harness cancel <run>`」を案内する。開始時と同じ版なら、消えた展開ディレクトリを作り直して続ける。
- 終了コード 5 の標準出力: プラグイン版の不一致は run を読む前に止まるので何も出さない（理由は標準エラー）。版をまたぐ `resume` の拒否は、状態を変えていない run の現在地（`status --json` と同じ JSON）を出す。`contract` の面では、`contract resume` と `contract status` は run の状態（`waiting` 等）のまま、`requested_action` をゲートの操作でなく `observe` × `human`（何を更新すべきかと、その後に `contract status` で確かめ直すことの案内）にし、理由を `summary` に添える（#283。設計 §5.6.1）。`contract start` は run を始めないので `state: failed`・`run_id: null` を出して理由を `summary` に入れる。
- 照合していないこと: 版をまたぐ `resume` では、プラグイン版を**今の CLI** の対応範囲とだけ照合する。run を始めた CLI が対応していた範囲は記録していないので、開始時の定義と今のプラグインの組み合わせは確かめない（#275 で問いとして上げた）。

## リリース（§6.4）

タグ `runtime/vX.Y.Z` の push（**タグを打つのは人**）で `.github/workflows/release-runtime.yml` が起動し、`make check` → `make dist VERSION=X.Y.Z` → GitHub Release の作成を行う。PR・ブランチの push・手動では起動しない。成果物:

| ファイル | 中身 |
| --- | --- |
| `harness_<X.Y.Z>_darwin_arm64.tar.gz` | macOS（Apple Silicon）の `harness` |
| `harness_<X.Y.Z>_darwin_amd64.tar.gz` | macOS（Intel）の `harness` |
| `harness_<X.Y.Z>_linux_amd64.tar.gz` | Linux（x86_64。WSL を含む）の `harness` |
| `harness_<X.Y.Z>_linux_arm64.tar.gz` | Linux（arm64）の `harness` |
| `checksums.txt` | 上の 4 つの sha256（`sha256sum` の書式） |

- 各アーカイブの中身は `harness` の 1 ファイル（`CGO_ENABLED=0`・`-trimpath`・版は `-ldflags` で埋める）。定義とスクリプトは埋め込み済み。
- 手元で作るときは `make dist VERSION=X.Y.Z`（`DIST_DIR`・`PLATFORMS` で置き場と対象を変えられる）。

## 開発時の使い方

品質ゲートはリポジトリのルートで `make check`（bash テスト・gofmt・`go vet`・`go test`・`harness validate`）。`make check` は先に `make bundle`（埋め込む写しを `internal/bundle/files/` へ作る）を行う。`runtime/` で `go test` を直接実行する場合も、定義やスクリプトを変えたら `make bundle` をやり直す（写しが作業ツリーと違えば `internal/bundle` のテストが落ちる）。

```bash
cd runtime
go run ./cmd/harness validate --workflow-dir workflows --scripts-dir ../plugin/scripts  # 作業ツリーの定義を検証（フラグ無しなら埋め込んだ写し）
go run ./cmd/harness run list-tests --input root=.. # command 種類だけのサンプルを実行
go run ./cmd/harness run --detach list-tests --input root=..  # 切り離して始め、run ID を出してすぐ戻る（status で追う）
go run ./cmd/harness runs --json
go run ./cmd/harness status <run-id> --json
go run ./cmd/harness resume <run-id> --input <値>    # ゲートを解決して次のラウンドへ
go run ./cmd/harness resume --detach <run-id> --input <値>  # ゲートを解決し、その後の進行を切り離してすぐ戻る（status で追う）
go run ./cmd/harness approve <run-id> --input <値>   # 人が端末から解決するゲート（decider: human の input 型）
go run ./cmd/harness cancel <run-id>
go run ./cmd/harness contract status <run-id>        # flywheel の接続契約 v1 の JSON（start・status・resume・cancel）
go run ./cmd/harness contract status --accept-kind review <run-id>  # レビュー待ちを kind: review で受け取る（宣言しなければ answer。設計 §5.6.1）
go run ./cmd/harness predict-conflicts 12 13         # 衝突の予測（読み取り専用。JSON を 1 つ出す）
go run ./cmd/harness graph ticket                    # ワークフローの形（読み取り専用。--json で JSON）
go run ./cmd/harness graph --run <run-id>            # run が使った定義の形に現在地を重ねる（状態は変えない）
```

- ワークフロー定義とスクリプトの置き場は `--workflow-dir` / `--scripts-dir` で指す。省略時は埋め込んだ写し（`make bundle` の時点の作業ツリーの内容）を展開して使う（上の「定義とスクリプトの置き場」）。
- 状態は `$HARNESS_STATE_DIR`、無ければ `$XDG_STATE_HOME/claude-harness`、無ければ `~/.local/state/claude-harness` の `runs/<run-id>/` に置かれる（`events.jsonl`・`state.json`・`logs/`）。試すときは `HARNESS_STATE_DIR` を一時ディレクトリへ向けるとよい。
- `llm` 種類が起動する `claude` は `$HARNESS_CLAUDE_BIN`、無ければ PATH の `claude`。`$HARNESS_CLAUDE_PERMISSION_MODE` が設定されていれば、その値を `claude` に `--permission-mode` でそのまま渡す（設定されていなければ渡さず、`claude` の既定と利用者の settings の allow で動く）。run には記録しないので、run を進めるプロセス（`run`・`resume`・`approve`・`contract start`・`contract resume`・`predict-conflicts`）ごとに設定する。薄い `/impl` は既定で `auto` を渡す（#299）。`workspace`・`pull-request` 種類と `pr-state` の観測が起動する `git`・`gh` は `$HARNESS_GIT_BIN`・`$HARNESS_GH_BIN`、無ければ PATH のもの（`command` 種類のスクリプトは PATH の `git`・`gh` を使う）。
- 終了コード（0 成功・1 失敗・2 使い方の誤り／定義の不正・3 待機〔ゲートで止まった〕・4 停止・5 版の不一致）は人向けのコマンドの割り当てである。flywheel 向けの接続契約 v1 は別の入口 `harness contract start|status|resume|cancel` が担い、JSON（`contract_version: 1`）を出力できたら終了コード 0 で終わる。待機・成功・失敗は JSON の `state` で表す（§5.6）。ワークフローが最上位に `facts`（名前 → `$steps.<段>.<欄>` の配列。欄は出力スキーマにある文字列）を宣言していて値があれば、JSON に任意のキー `facts`（名前 → 値。どちらも文字列）が出る。値は、並べた段のうち最後に成功して終わり、その欄を返した段のもので、状態によらず出す（値が無ければキーごと省く。上書きには書けない。#388 の S3-4）。同梱の `ticket` は `facts.self_review`（`implement`・`fix`・`respond` が返す `/self-review` の実行結果）を宣言するので、レビュー待ちの出力には毎回出る。`fix`・`respond` は `self_review`（`complete`・`incomplete`・`not_run`）を必須の欄として返し（欄の無い出力は型付きの出力の検査で拒まれる）、この段で `/self-review` を実行していなければ中身を変えていなくても `not_run` を返す（`implement` が `complete` の後に `respond` が `not_run` を返せば `facts.self_review` は `not_run`）。`respond` は、この段でコミットを足したら返す前に自分で作業ブランチへ通常の push（強制しない）をして `pushed` を返す。
- `predict-conflicts` も終了コードは「JSON を出力できたか」だけを表す（0 = 出力した）。

## 切り離した run（`run --detach`・`contract start`。Issue #347。再開は Issue #359）

`harness run` は既定では呼び出したプロセスの中で run を進めるので、呼び出し元が止められると（Claude Code の Bash ツールの待ち時間の上限など）、run はシグナルによる取り消し（`cancelled.actor=signal`）として記録される。`--detach` を付けると、run を始めた後、run を進めるプロセス（runner）を切り離して起動し、run ID を標準出力に 1 行出して終了コード 0 ですぐ戻る。その後の進み具合と終わりは `harness status <run-id> [--json]` で読む。`harness contract start` はフラグなしで常にこの形で始め、その時点の状態（多くは `running`）の契約 v1 の JSON をすぐ返す。

- runner は `harness` 自身の実行ファイルを新しいセッション（`setsid`）の子プロセスとして起動し直したもので、呼び出し元のプロセスグループ・端末・シグナルから切り離される。常駐のデーモンは持たない（run がゲートか終端に達したら終わる）。
- runner の標準入力は閉じ（`/dev/null`）、標準出力と標準エラーは run ディレクトリの `runner.log` へ流す（ゲートか終端に達したときの `status --json` と同じ JSON が最後に出る）。
- 環境変数（`HARNESS_PLUGIN_VERSION`・`HARNESS_CLAUDE_PERMISSION_MODE`・`HARNESS_STATE_DIR` ほか）と作業ディレクトリは、呼び出し元のものをそのまま引き継ぐ。
- runner は引き継いだときに `runner_started`（`command: detached`）に自分の PID と開始時刻（`pid_start`）を記録する。呼び出し元は、この記録を確かめてから戻る（30 秒以内に引き継がなければ終了コード 1 で、`runner.log` を見るよう標準エラーに出す）。
- run ID ごとのロック（run ディレクトリの `runner.lock` への `flock`）で、同じ run を 2 つのプロセスが進めないようにする。runner・同期の `run`・`resume`・`approve` がこのロックを取り、取れなければ何も記録せずに終了コード 1 で止まる。ロックはプロセスが終われば（落ちても）外れる。
- runner の生存は、PID の存在に加えて、記録した開始時刻と今のプロセスの開始時刻（`ps -o lstart=`）が一致することで確かめる（落ちた runner の PID が別のプロセスに再利用されても、生きているとみなさない）。開始時刻を記録する前の版で始めた run は、PID の存在だけで確かめる。runner が落ちた run は、次の `status`／`resume` で組み込みの `interrupted` ゲート（`rerun`／`abort`。契約では `answer` × `parent`）で待つ（§4.5）。ステップとステップの間で落ちた場合も同じで、`running` のまま残らない。ステップのプロセスがまだ生きている間だけは `running`・`runner_alive: false` のまま（プロセスが終われば、または `resume` が止めれば `interrupted` になる）。`rerun` は打ち切ったステップ（ステップの間で落ちた場合は次に実行するはずだったステップ）を新しいラウンドで実行する。

### 切り離した再開（`resume --detach`・`approve --detach`・`contract resume`。Issue #359）

`resume`・`approve` も既定では呼び出したプロセスの中で run を次のゲートか終端まで進めるので、レビュー対応（`respond`）やマージへ進める（`ready`）段で呼び出し元が止められると、run はシグナルによる取り消しになる。`--detach` を付けると、ゲートの解決だけをこのプロセスで行い、その後の進行を `run --detach` と同じ runner に渡してすぐ戻る。`harness contract resume` はフラグなしで常にこの形で再開する。付けなければ従来どおり同期。

- ゲートの解決（入力の検証・`observe` 型の観測・解決と遷移の記録）は呼び出したプロセスで同期に行う。拒否（受け付けない入力・`decider: human` のゲートへの `resume`・終わった run〔`already ended`〕・版の不一致など）は、従来どおりその場で終了コード 1（版の不一致は 5）と理由を返し、何も記録しない。`approve --detach` も端末での確認を取ってから解決する。
- `runner.lock` は解決の前に取る。別の runner が持っていれば、ゲートを解かずに終了コード 1 で止まる（従来の `resume` と同じ）。解決を記録した後にロックを放し、runner を起動する。解決の記録に入る `runner_started`（`command: resume`／`approve`）の PID はこのプロセスのもので、runner はそれを親から引き継ぐ（`command: detached`）。runner が引き継ぐまでの間はこのプロセスが生きているので、ほかの `resume`・runner は「進めている」として拒否される。
- 解決の記録で run がゲートか終端に着いた（遷移先が終端・`interrupted` ゲートの `abort` など）ときは、進めるものが無いので runner を起動せず、従来どおりその状態と終了コード（0・1・3）を返す。
- runner に渡せたら、その時点の状態（`status --json` と同じ JSON。多くは `running`、速い runner なら次のゲートで `waiting`）を標準出力に出し、終了コード 0 で戻る。その後は `harness status <run-id> [--json]` で読む。`contract resume` はその状態の契約 v1 の JSON を返す。
- runner が引き継ぐ前に終わった・起動できなかった場合は終了コード 1 で、`runner.log` を見るよう標準エラーに出す。ゲートは解かれた後なので、run は runner の居ない `running` として残り、上の規則どおり次の `status`／`resume` で `interrupted` ゲートで待つ（`rerun` で続ける）。新しい状態は作らない。ただし、解いた遷移が `interrupted: { fail: <理由> }` を持つ（そのラウンドに印がある）ときは、その場で印の理由の `failed` を記録して返す。

## 衝突の予測（`predict-conflicts`。§5.4.1・Issue #288）

同じリポジトリの複数 Issue（2〜20 件）について、実装で触りそうなファイルと、組ごとの共有ファイル・依存の向きを予測して JSON（`schema: harness.conflict-prediction/v1`）で返す。並列にするかは決めない（決定は呼び出し元）。作業ツリー・ブランチ・Issue は変更しない。

```bash
harness predict-conflicts [--max-budget-usd USD] <issue> <issue>...   # cwd のチェックアウトとその GitHub リポジトリが対象
```

- Issue ごとに `conflict-predict-issue` ワークフローの run を 1 本起動する（`fetch-issue.sh` で `gh issue view` → `issue-conflict-predictor` が cwd のチェックアウトのルートを探索）。同時に 4 本まで。run は状態の置き場に残る。
- 予測の run は `run` と同じくリポジトリの上書き（`.claude-harness/overrides/conflict-predict-issue.yaml`）を重ねて起動する（`--override` は持たない）。1 件分の予算は上書き後の `limits.budget_usd`。
- `--max-budget-usd` は口全体の上限（既定は件数 × 1 件分）。1 件分は上書き後の `limits.budget_usd`（同梱の定義では 1 USD）で、1 件分ずつ起動前に確保し、確保できない Issue は起動せず `budget_exhausted` にする。
- 出力の主なフィールド: `repository`・`head_sha`・`complete`・`error`（口全体を実行できなかったときだけ）・`issues[]`（`status` は `predicted` / `failed` / `budget_exhausted`）・`pairs[]`（`shared_files[]` は除外せずすべて出し、lockfile 等に `merge_friendly`、git が無視するパスに `ignored` の印。`dependency.first` は先に入れるべき側）・`cost_usd`。表は設計 §5.4.1。
- エージェントはインストール済みのプラグインから解決される。`issue-conflict-predictor` の `tools` に `StructuredOutput` が無い版のプラグインでは、予測が型付きの出力を返せず `failed` になる（#282 と同じ）。

- 待機（3）のとき stdout の JSON の `waiting[]` に、ゲート・決める主体・要求操作（`requested_action`）・受け付ける値・`requires_tty`・再開のコマンドが入る（§5.2）。

## ワークフローの形（`graph`。Issue #315・#316・#317）

定義の形（ステップ・遷移・ゲート・終端）を出す。設計は [`docs/harness-runtime-visualization.md`](../docs/harness-runtime-visualization.md)（Issue #308）が正本で、ここに入っているのはその §11 の段 1〜3 である。run を進めず、状態も変えない。接続契約 v1 には載せない（同 §8）。

```bash
harness graph [--format text|json|mermaid] [--json] [--workflow-dir DIR] [--scripts-dir DIR] [--override FILE] <workflow>
harness graph [--format text|json|mermaid] [--json] --run <run-id>
```

- 定義は `run`・`validate` と同じ手順で決める（フラグ無しなら埋め込んだ写し、`--workflow-dir` なら開発用の置き場）。`<workflow>` は名前かパス。
- `--format json`（別名 `--json`）は `schema: harness.workflow-graph/v1` の JSON を出す。`nodes` はステップ（定義の順）と終端（`fail:<理由>`・`done:<理由>`。初出の順）、`edges` は遷移で、上限つきの `goto` と `retry` は通常の行き先と尽きたときの行き先（`exhausted` を持つ）の 2 本になる。人のゲートは `gate.decider` と `gate.requires_tty` で分かる。`on` に書かれていない予約値は辺にせずステップの `fail_closed` に並べ、組み込みの `interrupted` ゲートは `builtin_gates` に置く。
- 上書きは `run`・`validate` と同じ置き場と順（リポジトリの `.claude-harness/overrides/<id>.yaml` → `--override FILE`）で重ね、上書き後の形を描く。`workflow.overrides` は読んだ上書き（`layer`・`path`・`sha256`・`copy`。`copy` は `--run` のときだけ値を持つ）、`workflow.changes` は効いた値（`run_started.workflow.changes` と同じ形）、`workflow.effective_hash` は上書き後の定義のハッシュ（上書きが無ければ `hash` と同じ値）。辺の `overridable` は元の定義の `overridable.routes` が宣言した候補（宣言が無ければ `null`）、`overridden` は付け替えた辺の元の行き先と層（`{"from": "merge", "layer": "arg"}`。付け替えていなければ `null`）。付け替えでだけ到達できなくなったステップは節点に残して `skipped: true` を付け、入ってくる辺は描かない（出ていく辺は残る）。上書きが不正なら `validate` と同じ文言で 2 で止まる。
- テキストでは、上書きがあれば見出しに `overrides:`・`changes:` の行を足し、付け替えた遷移に `(override arg, was merge)` を添える。`skipped` のステップは行の先頭に `-` を付け、その遷移の印を破線の形（`..>`・`..!`・`..=`・`..~`）にする。Mermaid では、上書きと効いた値を `%%` のコメントに書き、付け替えた辺は太線（`==>`）にして同じ注記をラベルに添え、`skipped` のステップにクラス `skipped` を付けて、そこから出る線を点線にし `linkStyle` で灰色にする。
- `--run <run-id>` は、run の記録から `resume` と同じ手順（`engine.Reopen`。元の定義のパスを読んでハッシュと照合する）で定義を組み立て直し、その形の `run` に現在地を入れる。`run_id`・`status`・`reason`・`runner_alive` と、unit ごとの `key`・`status`・`current_step`・`round`（`rounds[]` の数）・`waiting`（`status --json` の `waiting[]` の要素と同じ形。待っていなければ `null`）・`visited`（ステップごとの実行回数と最後の outcome）・`limits_used`・`budget` で、名前と値は `status --json` と同じ。上書きを重ねて始めた run は、`resume` と同じく run ディレクトリの上書きの写しを読んで記録の `sha256` と照合し、重ねた定義を `effective_hash` と照合してから描く（元の上書きのファイルやリポジトリの上書きは読まない）。`workflow.overrides` は run の記録の値（`status --json` の `workflow.overrides` と同じ）。上書きの記録が無い run（上書きなしで始めた run・上書きを記録する前の版で始めた run）は、元の定義をそのまま描く（`overrides`・`changes` は空、`skipped` は無い）。組み立て直せない（定義や上書きの写しを開始後に書き換えた等）ときは描かずに終了コード 1 で止まり、`harness status` で現在地を読めることを標準エラーに出す。`<workflow>` と `--run` の併用、`--run` と `--workflow-dir`・`--scripts-dir`・`--override` の併用は使い方の誤り（2）。
- `graph --run` は runner の居ない実行中の run を `interrupted` に記録し直さない（`status` と `resume` は記録し直す）。そのため `graph --run` では `run.status` が `running`・`runner_alive` が `false`・`waiting` が `null` のままで、テキストはそのことと、`status`・`resume` の後に `interrupted` ゲートで待つことを末尾に書く。
- `--format mermaid` は `flowchart TD` の 1 文書を出す（GitHub の Markdown の ` ```mermaid ` に貼れば図になる）。節点 id は `n0`・`n1` …（ラベルにステップ id と種類の欄）、形は `llm` 角丸・`command` 等は四角・`gate` 六角形・`select` ひし形・終端は円。辺のラベルは outcome（上限つきは `fail (rework<=3)`）で、同じ節点の間の素の辺は 1 本にまとめて outcome を ` / ` で並べる。尽きたときの辺は点線。人のゲートはクラス `human`、`--run` ではいまいるステップ（終わった run は達した終端）にクラス `current`、通ったステップに `visited` を付け、現在地の要約を `%%` のコメントに入れる。
- 既定の `text` は 1 ステップ 1 行（`->` 次のステップ・`!` 失敗・`=` 成功・`~` 上限つきの `goto`／`retry`、`[human]` 人が決めるゲート・`[tty]` 端末が要るゲート）。`--run` では行の先頭に `>`（いまいるステップ）・`*`（通ったステップ）を付け、行末に `(x2, last green)` のように実行回数と最後の outcome を添え、形の後に現在地の要約（待っていれば再開のコマンド）を置く。`$COLUMNS` が正の整数ならその幅、標準出力が端末ならその幅で、遷移の区切りでだけ折り返す（1 つの遷移の途中では切らない）。パイプ・リダイレクト先では折り返さない。
- 終了コード: 0 = 出力した、1 = run が見つからない・run の定義を組み立て直せない、2 = 使い方の誤り・定義の不正。run が待機中・停止済みでも 3・4 は返さない（run の状態は `run.status` で読む）。run を進めないので、版の照合（`$HARNESS_PLUGIN_VERSION`）はしない。

## `command` 種類の書き方

```yaml
steps:
  list:
    kind: command
    run: list-test-files              # <workflow-dir>/scripts/<名前>.sh か plugin/scripts/<名前>.sh を bash で起動する（同名が両方に在れば validate が拒否）
    with: { root: $inputs.root }      # --root <値> として渡す（YAML の順。配列はフラグを繰り返す。省略された任意の入力は渡さない）
    output: schemas/list-test-files.json   # stdout の JSON をこのスキーマで検証する
    outcome_field: status             # outcome を取るフィールド（既定 outcome）。代わりに exit: { 0: ok, 1: ng } も書ける
    timeout: 60s
    on:                               # outcome の値 → 遷移先。enum をすべて網羅する（一致だけ。条件式は無い）
      ok: { done: listed }
      no_test_files_found: { fail: no_test_files_found }
```

予約値（`step_error`・`step_timeout`・`invalid_output`・`budget_exhausted`）は `on` に書けば別の遷移へ送れ、書かなければ run は `failed` になる（fail-closed）。

## `llm` 種類の書き方

```yaml
limits:
  budget_usd: 40                      # unit の累計予算（USD）。llm ステップがあれば必須
steps:
  implement:
    kind: llm
    agent: claude-harness:feature-implementer   # 任意。--agent へ渡す（plugin/agents/<名前>.md の実在を検査）
    prompt: prompts/ticket-implement.md         # 本文。with の値と現在地は JSON のデータブロックとして添えて stdin で渡す
    session: new                      # new（--session-id を事前採番）| continue:<step>（その最新の session_id へ --resume）
    add_dirs: [ $steps.resolve.task_dir ]       # 任意。文字列の参照かリテラルの列。空でない値を --add-dir へ渡す（作業ディレクトリの外のファイルを読ませる。空文字は渡さない）
    with: { issue: $inputs.issue }
    output: schemas/implement-result.json       # --json-schema に渡し（最上位の $schema は落とす）、structured_output をこのスキーマで検証する
    budget_usd: 15                    # --max-budget-usd = min(budget_usd, 残予算)
    timeout: 90m
    on:
      pass: commit
      deviation: { gate: design-deviation }
```

- `session_id` と付与した上限額は `claude` を起動する**前**にイベント（`step_started`）へ記録する（§4.4）。
- 費用は結果の `total_cost_usd` を unit の累計へ加える。`continue` の実行では `claude` がセッションの累計を報告するので、同じセッションの前回の報告との差を数える。**費用が得られない（フィールド欠落・数値でない・JSON でない・非 0 終了・timeout・中断・停止）実行は、付与した上限額を消費したものとして数え、`unknown_cost_count` を増やす**（fail-closed。Q15）。
- 残予算が `min(budget_usd, 0.25 USD)` を下回ったら起動せず、outcome を予約値 `budget_exhausted` にする（`on` に書かなければ run は `failed`）。

## `gate` 種類の書き方

```yaml
  review:
    kind: gate
    type: input                       # input: resume の --input の値が outcome
    decider: any                      # human | parent | any
    requested_action: PR のレビューを待つ。対応が要れば respond、マージしてよければ ready
    inputs: [respond, ready]
    on:
      respond: { goto: fix, with: { failure: $gate.note } }   # $gate.note は resume の --note（遷移の with でだけ読める）
      ready: merge
  human-merge:
    kind: gate
    type: observe                     # observe: resume のたびに登録された観測で外部の実状態を確かめ、その結果が outcome
    decider: human
    observe: pr-state                 # 観測は Go に登録する（pr-state は PR-4）。未登録の名前は validate が拒否する
    requested_action: この PR のマージは人が行う（既定ブランチ宛と、上書きで統合ブランチ宛も人のマージにした場合）。マージ後に resume
    on: { merged: cleanup, open: { gate: human-merge }, closed: { fail: pr_closed } }
```

- `$gate.note` を `with` で渡す遷移は、既定で `--note` を必須にする（無ければ拒否）。遷移に `note: optional` を書くと `--note` を任意にでき、無いときの `$gate.note` は空文字になる（`goto` の遷移だけに書け、値は `optional` だけ。#377）。同梱の `ticket` は `review`・`review-human` の `respond` を `{ goto: respond, with: { note: $gate.note }, note: optional }` にしてあり、`harness resume <run> --input respond --note <差し戻しの理由>`（`review-human` なら端末から `harness approve <run> --input respond --note <指示>`）で渡した理由は、レビュー対応の段 `respond` の入力 `note` に届く。段は PR にレビューコメントが無くてもそれに対応する。注: プラグイン 5.1.0（harness CLI `runtime/v5.1.0`）より前の harness CLI では `--note` が `respond` に届かないので、PR にコメントしてから `respond` で再開する。
- ゲートに達すると unit のラウンドが閉じ、run は `waiting` になって `harness run` / `resume` は終了コード 3 で終わる（daemon は持たない）。
- `resume` はゲートを解決し、その遷移先から新しいラウンドを始める。閉じたラウンドのステップは再実行しない。run が開始時の定義から変わっていれば続けない（§7.3）。
- **端末（TTY）を要求するのは `type: input` かつ `decider: human` のゲートだけ**（Q9・N1）。`resume` はそれを解決できず `approve` を案内して止まる。`approve` は stdin が端末でなければ何も読まずに拒否し、端末なら対象の要約を表示して `yes` の入力を求める。解決の記録（`gate_resolved`）には `actor`（resume / approve）・`user`・`channel`（tty / non-tty）が残る。TTY の判定は「Claude が通常の道具立てで human ゲートを解決してしまうこと」を防ぐもので、疑似端末を作る（`script` 等）意図的な回避までは防げない（§5.3）。
- runner が落ちて止まったステップは組み込みの `interrupted` ゲート（`decider: any`・`rerun` / `abort`）で待つ。`rerun` はそのステップを新しいラウンドでやり直す。

## `select` 種類の書き方

```yaml
  e2e-route:
    kind: select
    value: $steps.analyze.e2e_target  # 参照 1 つ。参照先の出力スキーマで enum を持つ string（または $steps.<id>.outcome）
    on: { yes: e2e, no: publish }     # enum の値がそのまま outcome（一致だけ。比較・組み合わせは無い。Q12）
```

- 参照先のステップは、select へ至るどの経路でも先に成功していなければならない（validate が確かめる）。`$inputs`・`$edge`・`$gate.note`・`$gate.approved_ref` は選べない（enum が無い）。

## `reflect`（すでにある PR を既定ブランチへ上げる依頼。#388 の S3-6）

```
harness run reflect --input artifact_ref=<PR の URL か、統合ブランチの名前> [--input challenge_id=<ID>]
```

`artifact_ref` は、PR の URL（`https://<host>/<owner>/<repo>/pull/<番号>`）か、統合ブランチの名前（#409 の S3b-3。例: `integration/c-12`）。段は `adopt`（→ 統合ブランチの名前で、開いている PR が無いとき `describe` → `open` → `adopt`）→ `workspace` → `sync`（→ `sync-resolve`）→ `quality` → `push` → `review`（ゲート）→ `land`（→ `land-sync` → `land-sync-resolve` → `land-push` → `review`）→ `retire-route`（統合ブランチの名前を受けた依頼だけ `retire`）→ `cleanup`（`retire` が `kept` なら `cleanup-kept`）。段は 17。`sync` から下は `ticket` と同じ中身で、PR の番号と宛先は `adopt` の出力を読む（PR を見つけた道と作った道で、後ろの段は同じ `$steps.adopt.*` を読む）。

- `ensure-base`（`pull-request` の `action: ensure-base`、`with.branch`・`with.from`。`ticket` の `integration` 段。LLM を呼ばない。作業ツリーの払い出しより前で、run を始めたディレクトリで動く）: 統合ブランチが origin に無ければ、`from`（既定ブランチ）の先頭から作る。在れば動かさない（既定ブランチが進んでいても取り込まない）。作るのは `git push --porcelain --force-with-lease=refs/heads/<branch>: origin <SHA>:refs/heads/<branch>`（期待する値を空にした条件＝「無いときだけ作る」。素の push は在る統合ブランチを早送りで動かすので使わない）。`outcome`: `created`・`existing`（別の実行が先に作っていた場合を含む。先頭は読んだ値）・`refused`（origin が作ることを拒んだ。失敗の理由 `integration_create_failed`）・`unavailable`（origin へ届かない。理由 `remote_unavailable`）。同時に始まった 2 つの実行はどちらも失敗しない。作れた・在ったときは `workspace` イベント（`action: integration`）に名前と先頭を記録し、`harness contract` の `artifacts` に `{"kind":"branch","ref":"integration/c-12","role":"integration"}` と `{"kind":"commit","ref":"<先頭>","role":"integration"}` を 1 つずつ出す（`role` の無い要素の意味と数は変えない。統合先を使わない実行には出ない）。取り消し・失敗で終わっても作った統合ブランチは消さない。
- `adopt`（`pull-request` の `action: adopt`、`with.ref`）: PR の URL なら、起動したリポジトリの、開いていて、宛先が既定ブランチで、フォークからでなく、下書きでない PR を、この run の成果物として受ける（PR の番号・URL・ブランチ・先頭を記録）。`outcome`: `adopted`・`unsupported_ref`・`not_open`・`not_default_base`・`fork`・`draft`・`other_repo`（理由は `artifact_ref_invalid`・`pr_not_open`・`pr_not_default_base`・`pr_from_fork`・`pr_draft`・`pr_other_repo`）。`gh pr view <ref> --json …` と `gh repo view --json nameWithOwner,url,defaultBranchRef` で確かめる（`other_repo` は、ホストと `<owner>/<repo>` の両方を、起動したリポジトリと比べる）。**ブランチの名前**（`resolve-ticket.sh` の `valid_branch` と同じ形）なら、既定ブランチの名前は `unsupported_ref`、origin に無ければ `branch_missing`（理由 `integration_missing`）、あれば `ref` と既定ブランチを fetch して `gh pr list --head <ref> --base <既定ブランチ> --state open`（フォークからのものを除く）を読む: 1 件 → 下書きなら `draft`、そうでなければ `adopted`（`key` は `pr-<番号>`）／2 件以上 → `step_error`／0 件 → 既定ブランチに無いコミットが 0 個なら `empty`（理由 `integration_empty`）、1 個以上なら `no_pr`（`branch`・`base`・`head_sha` だけが入る。`pr_number` は 0）。出力は `pr_number`・`pr_url`・`branch`・`base`・`head_sha`・`key`・`source`（`pr`＝URL を受けた〔受けられなかったときも〕・`integration`＝ブランチの名前を受けて `adopted`・`no_pr`）・`detail`。
- `describe`（`llm`。`prompts/reflect-describe.md`・`schemas/reflect-describe.json`）: `no_pr` の後、作る PR の題名 1 行（リポジトリのコミットの規約に合う。squash で既定ブランチのコミットの題名になる）と概要だけを書く。読むだけで、ファイルを変えない・コミットしない・push しない・`gh` で書き込まない。run を始めたディレクトリで動く。`outcome`: `ok`・`failure`（理由 `describe_failed`）。
- `open`（`pull-request` の `action: open`、`with: { head, base, title, summary, challenge_id? }`。LLM を呼ばない。push はしない）: `adopt` と同じ読み方で、開いている PR が在れば `existing`（作らない）。無ければ、本文を Go が組み立て、`gh pr create --base <base> --head <head> --title <title> --body-file <ファイル>` で作る（`opened`）。どちらでも PR（番号・URL・ブランチ・先頭）を記録する。本文は決定的: 「概要」＝`summary`（Issue を閉じる記法は無効にする）／「入っているタスクの PR」＝`gh pr list --base <head> --state merged --json number,title,url,body` の全件の表／「Issue 参照」＝上の PR の本文のうち、**行の全体が `Closes #<番号>`・`Refs #<番号>` の形の行**だけを集め、重複を除く（両方にある番号は `Closes` だけ）／末尾に run の ID と `challenge_id`（在れば）。LLM の出力から `Closes` の行は作らない。作った PR の後は `adopt` へ戻り（`open_pr` 回まで。見つからなければ `pr_not_found`）、同じ統合ブランチへの 2 本目の依頼は在る PR を使う（PR を増やさない）。
- `retire`（`pull-request` の `action: retire`、`with: { pr, branch, base, head }`。LLM を呼ばない。`outcome`: `deleted`・`absent`・`kept`。どの結果でも run を失敗にしない）: 入った後の統合ブランチを origin から消す。`branch` が `base` か既定ブランチと同じなら `step_error`（消す命令を組み立てない）。`gh pr view <pr>` が「`MERGED`・宛先が `base`・head のブランチが `branch`・入った先頭が `head`」のすべてを満たさなければ（読めないときも）`kept`。統合ブランチ宛ての、開いている PR が在れば（読めないときも）`kept`。消すのは `git push --porcelain --force-with-lease=refs/heads/<branch>:<head> origin :refs/heads/<branch>`（origin の先頭が入った先頭と同じときだけ消える）。状態の行 `-` → `deleted`、`!` → `ls-remote` で読み直し、無ければ `absent`・在れば `kept`、行が無い（届かない）→ 3 回まで試して `kept`。`detail` に消した・残した理由を 1 文で入れる。消すのは origin の参照だけ（手元の `refs/remotes/origin/<branch>` は次の fetch の prune に任せる）。`kept` でも run は `succeeded`（理由 `landed_integration_kept`）。守りは [`docs/harness-runtime-overrides.md`](../docs/harness-runtime-overrides.md) §6.2 の規則 8。
- 作業ツリーは、`workspace` の `acquire` の `with: { mode: detached }`（リテラルの `detached` だけ。`provided` とは一緒に使えない）で、ブランチを checkout しない形で作る（`worktree-setup.sh --detach <鍵> <ブランチ> <base>`）。上げる PR のブランチが、作った側の作業ツリーで checkout されたままでも進める。`push` は `HEAD:refs/heads/<ブランチ>` へ行う。別の run の所有の印がある detached の作業ツリーには相乗りせず `conflict`（`worktree_conflict`）にする。
- 用意の検証（`quality`）は検査だけで、`fix` の段を持たない。落ちたら `quality_gate_red`、宣言が無ければ `quality_gate_undeclared` で失敗で終える。`options` は `land` だけ（`respond`・`ready` は受けない）。`facts` は宣言しない（出力に `facts` は出ない）。
- 既定ブランチへは、`land`（`--approved-ref` に通した先頭のコミット）を受けるまで入れない。入れ方・確かめは `ticket` の `land` と同じ（先頭の一致と宛先の最新を含むことを確かめ、`gh pr merge --squash --match-head-commit`）。入れた後、**PR の URL を受けた依頼**は origin の作業ブランチを消さない（リポジトリの設定に任せる。`retire` を通らない）。**統合ブランチの名前を受けた依頼**は `retire` で統合ブランチを消す。取り消し・失敗では統合ブランチを消さず、作った PR も閉じない（片付けるのはこの run が作った作業ツリーだけ）。終わりの理由は `landed`・`landed_integration_kept`（統合ブランチを残した）・`landed_worktree_dirty`。成果物は、レビュー待ちでは PR・ブランチ・`role` の無い `commit` が 1 つで、`role` の付いた要素は出さない。同じ統合ブランチへの 2 本目の依頼は、在る PR を使い、作業ツリーの鍵（`pr-<番号>`）が同じなので `worktree_conflict` で止まる。
- **最上位の `release_on`**（`[cancelled, failed]` のうちの値。`succeeded` は書けない。上書きでは書けない）: その終わり方をするとき、**終わりのイベント（`run_cancelled`・`run_finished` の `failed`）を書く前に**、この run が作った作業ツリー（所有の印で確かめる）を `worktree-cleanup.sh --force` で消し、`workspace` イベント（`released`）を残す。`run_started` に写しを記録するので、終わりを記録する側（runner・runner が居ないときの `harness cancel`・`status`/`resume` の後始末・runner を起動できなかった `resume`）は定義を読み込まずに動く。消せなくても終わりは成立させ、理由を `released` の記録と標準エラーに残す。既定ブランチへは入れず、PR は閉じない。`ticket` は `release_on` を書かない（取り消し・失敗で作業ツリーを残す、いまの動き）。
- 同じ PR への依頼が 2 本重なると、後の方は `worktree_conflict` で失敗する（先の run の作業ツリーは消さない）。

## `workspace` 種類の書き方

```yaml
  workspace:
    kind: workspace
    action: acquire                   # provided | created | reused | conflict
    with: { issue: $inputs.issue, branch: $steps.analyze.branch, base: $steps.resolve.base, provided: $inputs.worktree }
    on: { provided: implement, created: implement, reused: implement, conflict: { fail: worktree_conflict } }
  cleanup:
    kind: workspace
    action: release                   # released | kept | dirty
    on: { released: { done: merged }, kept: { done: merged }, dirty: { done: merged_worktree_dirty } }
```

- `acquire`: `provided`（呼び出し元が渡した worktree。在るディレクトリ・作業ツリーの最上位・run を開始したリポジトリと同じリポジトリであることを確かめる）があれば `provided`。無ければ `plugin/scripts/worktree-setup.sh <key か issue> <branch> <base>` を呼んで `created` / `reused`（`with.key`〔`issue-<n>`・`task-<n>`・`pr-<n>`〕があれば key を、無ければ `with.issue` の数字を渡す。`issue` は任意で、0 は「無い」と読む。どちらも無ければ `step_error`。作業ツリーの場所は `<root>/<鍵>`、ブランチは `{type}/<鍵>-{説明}`）。払い出し先が別ブランチの worktree・未登録のディレクトリ・別のリポジトリなら `conflict`。払い出しはプロセスの中で直列化する（スクリプトの mkdir ロックは第二層）。
- 払い出した後のステップ（`command`・`llm`・`pull-request`・observe 型ゲートの観測）は作業ツリーの中で動く（`release` の後は run を開始したディレクトリに戻る）。
- `release`: **この run が作ったものだけ**を `worktree-cleanup.sh <path> --skip-if-dirty` で消す（`released`）。「この run が作った」は、作ったときに作業ツリーの git dir へ書いた印（`claude-harness-owner`: run id と unit）で確かめる（払い出し先のパスは同じ Issue の run どうしで同じなので、パスだけでは判定しない）。呼び出し元の作業ツリーが base そのもの・detached なら `conflict`。呼び出し元が渡したもの・この run が作っていない再利用は消さない（`kept`）。未コミットの変更があれば消さない（`dirty`）。
- `with.mode`（任意。リテラルの `detached` だけ）: 作業ツリーを、ブランチを checkout しない形で作る（`worktree-setup.sh --detach`。ブランチが origin に無ければ `step_error`）。`provided` とは一緒に使えない（読み込みで拒否）。
- 出力（`$steps.<id>.worktree_path` 等）の形は Go が決める（`output` は書かない）。

## `pull-request` 種類の書き方

```yaml
  publish:
    kind: pull-request
    with:
      base: $steps.resolve.base       # 必須
      closes: $steps.resolve.closes   # 省略可（本文の Closes #N。省略か 0 なら closing キーワードを書かない）
      refs: $steps.resolve.refs       # 省略可（本文の Refs #N。Issue 番号の配列）
      title: $steps.implement.pr_title        # 必須（LLM が書くのは題名と要約だけ）
      summary: $steps.implement.summary       # 必須
      behaviors: $steps.implement.behaviors   # 振る舞いの一覧（kind・name・guarantees の配列。全件を表で載せる。0 件は「なし」）
      quality: $steps.implement.outcome       # pass | skip（skip は「未検証あり」と明記する。I7）
      residual_findings: $steps.implement.residual_findings   # 全件を転記する（件数へ丸めない。I13）
      unverified: $steps.implement.unverified
      cross_repo: $steps.implement.cross_repo_attestation
    on: { opened: ci, updated: ci }   # 出力: pr_number・pr_url・branch・head_sha
```

- 作業ブランチを `git push -u origin refs/heads/<branch>:refs/heads/<branch>` し、そのブランチの open な PR（fork からの同名ブランチの PR は除く）が在れば push だけで `updated`（本文は書き換えない。W4）、無ければ `gh pr create --body-file` で `opened`。作業ブランチが base そのもの・リポジトリの既定ブランチ・open な PR の base が違う・open な PR が複数、なら push せず／作らず `step_error`（fail-closed）。
- PR 本文（概要・振る舞いの一覧・品質ゲート・未検証・残指摘・クロスリポジトリ確証）は with の値から Go が決定的に作る。Issue 参照は概要の直後に `Closes #N`、続けて `refs` の `Refs #N` を 1 行ずつ置く。
- 同梱の `ticket` の入力（#388 の S3-1）: `issue`（任意。PR が閉じる対象）・`base`・`worktree`・`task_file`（タスクの文面のファイルの絶対パス。あれば作業の範囲の正本。解釈せず、`resolve` は在ることだけを確かめ、run ディレクトリの下の `task/task.md` へ写して、`analyze`・`implement` へ写しのパスを渡す。写した後に元のファイルが変わっても run は写しを読む。`command` の段は run ディレクトリの絶対パスを環境変数 `HARNESS_RUN_DIR` で受け取る）・`task_id`（`T-<1 以上の整数>`。作業ツリーとブランチの名前の鍵 `task-<n>` になる）・`uses_integration`（`true`・`false`。`true` なら宛先は統合ブランチ `integration/<challenge_id を小文字にしたもの>` に決まり、`resolve` の後の `integration`〔`pull-request` の `action: ensure-base`〕が、origin に無ければ既定ブランチの先頭から作る。在れば動かさない。`base`・Issue 本文の `Base:` 行は使わず、`base` を一緒に渡すと `input_invalid`）・`challenge_id`（`uses_integration` が `true` のとき必須で、統合ブランチの名前の鍵。`^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$`、`..` を含まず、末尾が `.`・`.lock` でない。無い・形が違うと `input_invalid`。`false` のときは受けるだけ）。**値が空の文字列の入力（`--input NAME=`）は、型に関わらず「無い」と読み**、`run_started.inputs` に入れない（同じ名前を 2 度渡す誤りは、空でも数える）。入力どうしの条件は `resolve` が確かめ、満たさなければ `input_invalid`（`issue` も `task_file` も無い／`task_file` が絶対パスでない・読めない／`task_id` の形が違う／`issue` も `task_id` も無い／`uses_integration` が `true`・`false` 以外／`uses_integration` が `true` で `challenge_id` が無い・形が違う・`base` も渡された）で止まる（run は始まり、すぐ `failed` になる）。名前の鍵 `key` は `task_id` があれば `task-<n>`、無ければ `issue-<n>`（いまと同じ場所・名前）。`task_file` があるときは `Base:` 行を読まず（宛先は `base` か既定ブランチ）、Issue 本文からは `Refs:`・`Closes: なし` 行だけを読む。`resolve` は文面のファイルを、この run だけの置き場（run ディレクトリの下の `task/`。そのファイルだけが在る）へ `task.md` として写し（元のファイルの親ディレクトリも、run ディレクトリの全体も LLM の段へ渡さない。置き場は run の記録と同じだけ残る）、出力に `key`・`task_file`（写しのパス。段が読む正本）・`task_dir`（写しのあるディレクトリ。`analyze`・`implement`・`e2e` が `add_dirs` で `claude` へ渡す）・`scope`（`issue` / `task_file`）を足し、`issue` は無ければ 0。
- 同梱の `ticket` では、`resolve-ticket` が Issue 本文の `Refs: #N[, #M]` 行と `Closes: なし` 行を `Base:` 行と同じ読み方（HTML コメントとコードブロックの中は読まない）で読み、`closes`・`refs` を決める。どちらの行も無ければ `Closes #<issue>` だけになる。`Refs:` 行に `#<番号>` 以外の値がある・`Closes:` 行の値が「なし」以外なら `links_invalid` で止まる（#305）。作った本文は run の `logs/<step>.<n>.body.md` に残る。
- **`action`（#388 の S3-3）**: `pull-request` は `action` を書ける（書かなければ `publish` で、上の動き）。どれも決定的な Go の段で、LLM を呼ばない。`sync`・`push`・`land` は、返す文を出力の `detail` に入れる（`land` は `head_sha`〔確かめた PR のいまの先頭〕・`merge_commit` も）。`rebase`・強制 push はしない。
  - `sync`（`with: { base, expect_head? }`。`outcome`: `current`・`synced`・`conflict`・`unresolved`・`not_merge_only`・`diverged`・`head_moved`・`unavailable`）: 宛先の最新（確かめた `refs/remotes/origin/<base>` の SHA。同名のタグ・ブランチには解決されない）を `git merge --no-ff --no-edit` で作業ブランチへ取り込む（push はしない）。衝突は、マージの途中のまま `conflict` を返し（`head_before`・`base_sha` を出力に残す）、LLM の段（`prompts/sync-resolve.md`）が直してから `sync` へ戻る。戻ったときは、`HEAD` が「第 1 の親 = `head_before`・第 2 の親 = `base_sha`」のマージのコミットであることを機械が確かめる（違えば `not_merge_only`）。`expect_head`（`land` の後の取り込みと、`reflect` の最初の取り込みが渡す。`ticket` の最初の取り込みは渡さない）は、最初に入ったときだけ手元の `HEAD` と比べる（違えば `head_moved`。`ticket`・`reflect` はこれを失敗の理由 `local_head_mismatch` で終える）。衝突を直した後の再入で origin へ届かないときは、`unavailable` ではなく失敗（`step_error`）で終える。
  - `push`（`with: { pr, base }`。`outcome`: `pushed`・`unchanged`・`rejected`・`unavailable`）: `git push --porcelain origin HEAD:refs/heads/<作業ブランチ>`（強制しない）。既定ブランチと PR の宛先そのものへは push しない。PR の先頭（`Workspace.head_sha`）を記録する。
  - `land`（`with: { pr, base, approved_ref }`。`outcome`: `landed`・`behind`・`mismatch`・`blocked`・`closed`・`merged_other`・`base_changed`・`not_confirmed`）: PR の先頭が `approved_ref`（ゲートの解決の `--approved-ref`。`approved_ref` は `$edge` で受け、ゲートの解決からしか届かない）と一致し、宛先の最新を含み、下書きでなくチェックが通っているときだけ、`gh pr merge <pr> --squash --match-head-commit <approved_ref> --subject "<PR の題名> (#<pr>)"` で入れる（出来るコミットの題名は、PR のコミットの数に関わらず「PR の題名 (#番号)」。`--auto`・`--admin`・`--delete-branch` は付けない）。入れた後は PR を読み直して確かめる。確かめる所と入れる所は 1 つの段の中にあり、上書きでは付け替えられない。`land` を受けられるのは `ticket`・`reflect` のレビュー待ち（`options` に `land`）だけで、入れ終えるかレビュー待ちへ戻るまで他の待ちへ移らない（失敗で終える）。
  - `adopt`（`with: { ref }`。`outcome`: `adopted`・`no_pr`・`unsupported_ref`・`branch_missing`・`empty`・`not_open`・`not_default_base`・`fork`・`draft`・`other_repo`）: すでにある PR（URL）か、統合ブランチの名前の、開いている PR を、この run の成果物として受ける（`reflect` 用。上の「`reflect`」）。
  - `open`（`with: { head, base, title, summary, challenge_id? }`。`outcome`: `opened`・`existing`）・`retire`（`with: { pr, branch, base, head }`。`outcome`: `deleted`・`absent`・`kept`）: 統合ブランチを既定ブランチへ上げる `reflect` の段（上の「`reflect`」）。
- observe 型ゲートの観測 `pr-state`（`with: { pr: <PR 番号> }`）は `gh pr view` で PR の実状態を確かめ、`merged` / `open` / `closed` を返す。
