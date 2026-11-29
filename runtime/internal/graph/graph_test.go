package graph

import (
	"bytes"
	"encoding/json"
	"reflect"
	"sort"
	"strings"
	"testing"
	"time"

	"github.com/masanami/claude-harness/runtime/internal/workflow"
)

const (
	repoWorkflows = "../../workflows"
	repoScripts   = "../../../plugin/scripts"
	testWorkflows = "../engine/testdata/workflows"
	testScripts   = "../engine/testdata/scripts"
)

func init() {
	// テスト用の定義（engine/testdata/workflows/gates.yaml）の observe ゲートが使う観測。
	workflow.RegisterObservation("fake-state", []string{"merged", "open", "closed"})
}

func load(t *testing.T, dir, scripts, id string) *workflow.Workflow {
	t.Helper()
	wf, err := workflow.LoadAndValidate(dir+"/"+id+".yaml", workflow.Options{ScriptsDir: scripts})
	if err != nil {
		t.Fatal(err)
	}
	return wf
}

func node(t *testing.T, g *Graph, id string) *Node {
	t.Helper()
	for i := range g.Nodes {
		if g.Nodes[i].ID == id {
			return &g.Nodes[i]
		}
	}
	t.Fatalf("no node %q", id)
	return nil
}

func edgesFrom(g *Graph, from, outcome string) []Edge {
	var out []Edge
	for _, e := range g.Edges {
		if e.From == from && e.Outcome == outcome {
			out = append(out, e)
		}
	}
	return out
}

// ticket.yaml の 21 ステップが定義の順に並び、終端はその後に初出の順で、同じ理由の終端は 1 つにまとまる（§3.2）。
func TestTicketNodes(t *testing.T) {
	g := Build(load(t, repoWorkflows, repoScripts, "ticket"), SourceWorkflowDir, "1.2.3")
	wantSteps := []string{"resolve", "integration-route", "integration", "analyze", "workspace", "implement", "self-review-route", "fix", "commit", "sync", "sync-resolve", "e2e-route", "e2e", "quality", "publish", "ci",
		"ci-pending", "review", "land", "land-sync", "land-sync-resolve", "land-push", "respond", "review-human", "merge-route", "merge", "human-merge", "design-deviation", "cleanup"}
	var steps, terms []string
	for _, n := range g.Nodes {
		if n.Terminal() {
			terms = append(terms, n.ID)
			continue
		}
		if len(terms) > 0 {
			t.Fatalf("step %s comes after a terminal", n.ID)
		}
		steps = append(steps, n.ID)
	}
	if !reflect.DeepEqual(steps, wantSteps) {
		t.Fatalf("steps = %v", steps)
	}
	if g.Entry != "resolve" {
		t.Fatalf("entry = %q", g.Entry)
	}
	wantTerms := []string{"fail:base_missing", "fail:links_invalid", "fail:input_invalid", "fail:integration_create_failed", "fail:remote_unavailable", "fail:worktree_conflict", "fail:quality_gate",
		"fail:self_review_incomplete", "fail:commit", "fail:sync_conflict", "fail:sync_not_merge_only", "fail:branch_diverged", "fail:local_head_mismatch",
		"fail:e2e", "fail:quality_gate_red", "fail:quality_gate_undeclared", "fail:ci_red", "fail:ci_timeout", "fail:pr_closed", "fail:merged_unapproved", "fail:pr_base_changed",
		"fail:merge_not_confirmed", "fail:push_rejected", "fail:push_failed", "fail:aborted_by_human", "done:merged", "done:merged_worktree_dirty"}
	if !reflect.DeepEqual(terms, wantTerms) {
		t.Fatalf("terminals = %v", terms)
	}
	into := 0
	for _, e := range g.Edges {
		if e.To == "fail:quality_gate" {
			into++
		}
	}
	if into != 2 {
		t.Fatalf("edges into fail:quality_gate = %d, want 2 (implement.failure and fix.failure)", into)
	}
	// 設計文書 §12 の数: 53 本（尽きたときの辺 3 本を含む）に、quality（#326）の 4 本（pass・fail・fail が尽きたとき・undeclared）と、
	// ci の skipped（#363。CI の運用の宣言が after-merge で CI を待たなかった）の 1 本と、self-review-route（#381）の 5 本
	// （complete・incomplete と not_run の implement へ戻る辺 2 本と、それぞれが尽きたときの辺 2 本）と、resolve の input_invalid・integration_unsupported（#391）の 2 本を足した 65 本に、
	// 取り込みと land（#388 の S3-3）の 35 本（sync 9・sync-resolve 2・review.land 1・land 8・land-sync 9・land-sync-resolve 2・land-push 4。commit の遷移先の付け替えは数えない）を足した 100 本。
	// さらに統合先の受け口（§5.6.3）: resolve の integration_unsupported の辺 1 本が減り、integration-route の 2 本と integration（ensure-base）の 4 本が増えて 105 本。
	if len(g.Edges) != 105 {
		t.Fatalf("edges = %d, want 105", len(g.Edges))
	}
	if n := node(t, g, "implement"); n.Kind != "llm" || n.Agent != "claude-harness:feature-implementer" || n.BudgetUSD != 15 ||
		FormatDuration(n.Timeout) != "90m" {
		t.Fatalf("implement = %+v", n)
	}
	if n := node(t, g, "merge-route"); n.Select == nil || n.Select.Value != "$steps.resolve.base_kind" {
		t.Fatalf("merge-route = %+v", n)
	}
}

// 人のゲートは名前ではなく decider で決まる。ticket.yaml では review-human・human-merge・design-deviation の 3 つで、
// input 型の 2 つだけが端末を要る（observe 型の human-merge は要らない）。
func TestTicketHumanGates(t *testing.T) {
	g := Build(load(t, repoWorkflows, repoScripts, "ticket"), SourceWorkflowDir, "1.2.3")
	var human, tty, gates []string
	for _, n := range g.Nodes {
		if n.Gate == nil {
			continue
		}
		gates = append(gates, n.ID)
		if n.Gate.Decider == workflow.DeciderHuman {
			human = append(human, n.ID)
		}
		if n.Gate.RequiresTTY {
			tty = append(tty, n.ID)
		}
	}
	if !reflect.DeepEqual(gates, []string{"ci-pending", "review", "review-human", "human-merge", "design-deviation"}) {
		t.Fatalf("gates = %v", gates)
	}
	if !reflect.DeepEqual(human, []string{"review-human", "human-merge", "design-deviation"}) {
		t.Fatalf("human gates = %v", human)
	}
	if !reflect.DeepEqual(tty, []string{"review-human", "design-deviation"}) {
		t.Fatalf("tty gates = %v", tty)
	}
	hm := node(t, g, "human-merge").Gate
	if hm.Observe == nil || *hm.Observe != "pr-state" || hm.Inputs != nil {
		t.Fatalf("human-merge gate = %+v", hm)
	}
}

// テスト用の定義（ゲートの名前が ticket と違う）でも、decider と型だけで人のゲートと端末の要否が決まる。
func TestHumanGatesFollowTheDecider(t *testing.T) {
	g := Build(load(t, testWorkflows, testScripts, "gates"), SourceWorkflowDir, "dev")
	want := map[string][2]bool{ // id → {human, requires_tty}
		"deviation": {true, true}, "merge-wait": {true, false}, "ask-parent": {false, false}, "ask-any": {false, false},
	}
	for id, w := range want {
		gt := node(t, g, id).Gate
		if (gt.Decider == workflow.DeciderHuman) != w[0] || gt.RequiresTTY != w[1] {
			t.Errorf("%s: decider %s requires_tty %v, want human=%v tty=%v", id, gt.Decider, gt.RequiresTTY, w[0], w[1])
		}
	}
	var buf bytes.Buffer
	WriteText(&buf, g, 0)
	for _, l := range strings.Split(buf.String(), "\n") {
		f := strings.Fields(l)
		if len(f) < 2 || f[1] != "gate" {
			continue
		}
		if strings.Contains(l, "[human]") != want[f[0]][0] || strings.Contains(l, "[tty]") != want[f[0]][1] {
			t.Errorf("text line for %s: %q", f[0], l)
		}
	}
}

// 上限つきの goto と retry は、通常の行き先と尽きたときの行き先の 2 本の辺になる（§3.3）。
func TestExhaustedEdgesAreSeparate(t *testing.T) {
	g := Build(load(t, repoWorkflows, repoScripts, "ticket"), SourceWorkflowDir, "dev")
	red := edgesFrom(g, "ci", "red")
	if len(red) != 2 ||
		!reflect.DeepEqual(red[0], Edge{From: "ci", Outcome: "red", Kind: "goto", To: "fix", Carries: []string{"failure"}, Limit: "rework"}) ||
		!reflect.DeepEqual(red[1], Edge{From: "ci", Outcome: "red", Kind: "fail", To: "fail:ci_red", Exhausted: &Exhausted{Limit: "rework"}}) {
		t.Fatalf("ci.red = %+v", red)
	}
	to := edgesFrom(g, "ci", "timeout")
	if len(to) != 2 ||
		!reflect.DeepEqual(to[0], Edge{From: "ci", Outcome: "timeout", Kind: "retry", To: "ci", Retry: 1}) ||
		!reflect.DeepEqual(to[1], Edge{From: "ci", Outcome: "timeout", Kind: "gate", To: "ci-pending", Exhausted: &Exhausted{Retry: 1}}) {
		t.Fatalf("ci.timeout = %+v", to)
	}
	// 上限の無い goto は 1 本のまま。
	if fd := edgesFrom(g, "design-deviation", "follow-decision"); len(fd) != 1 || fd[0].Kind != "goto" || fd[0].Limit != "" {
		t.Fatalf("design-deviation.follow-decision = %+v", fd)
	}
}

// 予約値は on に書かれたものだけが辺になり、書かれていないものは fail_closed に並ぶ（§3.4）。
func TestReservedOutcomes(t *testing.T) {
	g := Build(load(t, testWorkflows, testScripts, "timeout"), SourceWorkflowDir, "dev")
	n := node(t, g, "sleep")
	if !reflect.DeepEqual(n.FailClosed, []string{"step_error", "invalid_output", "budget_exhausted"}) {
		t.Fatalf("fail_closed = %v", n.FailClosed)
	}
	if e := edgesFrom(g, "sleep", "step_timeout"); len(e) != 1 || e[0].To != "done:timeout_routed" {
		t.Fatalf("step_timeout edge = %+v", e)
	}
	tk := Build(load(t, repoWorkflows, repoScripts, "ticket"), SourceWorkflowDir, "dev")
	for _, e := range tk.Edges {
		if workflow.IsReserved(e.Outcome) {
			t.Fatalf("ticket has no reserved outcome in on, but got edge %+v", e)
		}
	}
	if !reflect.DeepEqual(node(t, tk, "review").FailClosed, workflow.ReservedOutcomes) {
		t.Fatalf("review fail_closed = %v", node(t, tk, "review").FailClosed)
	}
}

// JSON の形（§3.1〜§3.3）: 上書きが無ければ overrides・changes は空の配列、overridden は null、run は null。
// overridable は元の定義の overridable.routes が宣言した遷移だけが候補を持ち、ほかは null。節点は種類の持つフィールドだけを持つ。
func TestJSONShape(t *testing.T) {
	g := Build(load(t, repoWorkflows, repoScripts, "ticket"), SourceEmbedded, "1.2.3")
	b, err := json.Marshal(g)
	if err != nil {
		t.Fatal(err)
	}
	var doc map[string]any
	if err := json.Unmarshal(b, &doc); err != nil {
		t.Fatal(err)
	}
	if doc["schema"] != SchemaV1 || doc["entry"] != "resolve" || doc["run"] != nil {
		t.Fatalf("top = %v %v %v", doc["schema"], doc["entry"], doc["run"])
	}
	if _, ok := doc["run"]; !ok {
		t.Fatal("run must be present (null)")
	}
	w := doc["workflow"].(map[string]any)
	if w["source"] != "embedded" || w["cli_version"] != "1.2.3" || w["hash"] == "" || w["effective_hash"] != w["hash"] {
		t.Fatalf("workflow = %v", w)
	}
	for _, k := range []string{"overrides", "changes"} {
		if a, ok := w[k].([]any); !ok || len(a) != 0 {
			t.Fatalf("workflow.%s = %#v, want []", k, w[k])
		}
	}
	if !reflect.DeepEqual(doc["limits"], []any{map[string]any{"name": "budget_usd", "value": 40.0}, map[string]any{"name": "rework", "value": 3.0}, map[string]any{"name": "self_review", "value": 1.0}, map[string]any{"name": "self_review_rounds", "value": 3.0}, map[string]any{"name": "sync_resolve", "value": 3.0}}) {
		t.Fatalf("limits = %v", doc["limits"])
	}
	if !reflect.DeepEqual(doc["builtin_gates"], []any{map[string]any{"id": "interrupted", "type": "input", "decider": "any",
		"inputs": []any{"rerun", "abort"}}}) {
		t.Fatalf("builtin_gates = %v", doc["builtin_gates"])
	}
	keys := func(m map[string]any) []string {
		var ks []string
		for k := range m {
			ks = append(ks, k)
		}
		sort.Strings(ks)
		return ks
	}
	wantKeys := map[string][]string{
		"resolve":     {"description", "fail_closed", "id", "kind", "skipped", "timeout"},
		"implement":   {"agent", "budget_usd", "description", "fail_closed", "id", "kind", "skipped", "timeout"},
		"review":      {"description", "fail_closed", "gate", "id", "kind", "skipped"},
		"e2e-route":   {"description", "fail_closed", "id", "kind", "select", "skipped"},
		"publish":     {"description", "fail_closed", "id", "kind", "skipped"},
		"done:merged": {"id", "kind", "reason"},
	}
	for _, n := range doc["nodes"].([]any) {
		m := n.(map[string]any)
		if want, ok := wantKeys[m["id"].(string)]; ok && !reflect.DeepEqual(keys(m), want) {
			t.Errorf("node %s keys = %v, want %v", m["id"], keys(m), want)
		}
		if m["id"] == "review" {
			gt := m["gate"].(map[string]any)
			if gt["observe"] != nil || gt["requires_tty"] != false || !reflect.DeepEqual(gt["inputs"], []any{"respond", "ready", "land"}) {
				t.Errorf("review gate = %v", gt)
			}
		}
	}
	declared := map[string]any{}
	for _, e := range doc["edges"].([]any) {
		m := e.(map[string]any)
		if v, ok := m["overridden"]; !ok || v != nil {
			t.Fatalf("edge %v: overridden must be null", m)
		}
		v, ok := m["overridable"]
		if !ok {
			t.Fatalf("edge %v: overridable must be present", m)
		}
		if v != nil {
			declared[m["from"].(string)+"."+m["outcome"].(string)] = v
		}
	}
	if !reflect.DeepEqual(declared, map[string]any{"merge-route.integration": []any{"merge", "human-merge"}, "e2e-route.no": []any{"quality", "e2e", "publish"},
		"e2e.pass": []any{"quality", "publish"}, "respond.pushed": []any{"quality", "ci"}}) {
		t.Fatalf("overridable edges = %v", declared)
	}
}

func TestFormatDuration(t *testing.T) {
	for in, want := range map[string]string{"90m": "90m", "2m": "2m", "60s": "1m", "90s": "90s", "1500ms": "1.5s", "2h": "120m"} {
		d, err := time.ParseDuration(in)
		if err != nil {
			t.Fatal(err)
		}
		if got := FormatDuration(d); got != want {
			t.Errorf("FormatDuration(%s) = %q, want %q", in, got, want)
		}
	}
}

// land（宛先へ入れる段）の後は、入れ終えるか、レビュー待ち（review）へ戻るまで、ほかの待ちへ移らない（#388 の契約）。
// land から出る道を、review に着いたところで止めて辿り、着ける待ち（ゲート）が review だけであること。ほかの待ち（人のゲート・
// ci-pending・human-merge など）へ着く道があれば、入れた後の run が flywheel の見えない所で止まる。
func TestNothingWaitsAfterLandExceptTheReviewGate(t *testing.T) {
	g := Build(load(t, repoWorkflows, repoScripts, "ticket"), SourceWorkflowDir, "1.2.3")
	gates := map[string]bool{}
	for _, n := range g.Nodes {
		if n.Gate != nil {
			gates[n.ID] = true
		}
	}
	seen := map[string]bool{"land": true}
	reachedGates := map[string]bool{}
	queue := []string{"land"}
	for len(queue) > 0 {
		from := queue[0]
		queue = queue[1:]
		for _, e := range g.Edges {
			if e.From != from || seen[e.To] {
				continue
			}
			seen[e.To] = true
			if gates[e.To] {
				reachedGates[e.To] = true
				continue // 待ちに着いたところで止める（その先は、待ちの解決で別のラウンドが始まる）
			}
			queue = append(queue, e.To)
		}
	}
	if len(reachedGates) != 1 || !reachedGates["review"] {
		t.Fatalf("the waits reachable from land = %v, want only review", reachedGates)
	}
	// 入れた後の道: land が入れ終えれば片付け（cleanup）へ。取り込む道（land-sync・land-push）はレビュー待ちへ戻る。
	for _, id := range []string{"cleanup", "land-sync", "land-sync-resolve", "land-push"} {
		if !seen[id] {
			t.Errorf("step %s is not reachable from land", id)
		}
	}
	if seen["merge"] || seen["human-merge"] || seen["respond"] {
		t.Errorf("land must not lead to the ready path or to a respond round: %v", seen)
	}
}
