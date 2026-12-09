package cli

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

// 品質ゲートの宣言で、ゲートごとに実行するディレクトリを指定できる（#436）: ゲートの値は文字列に加えて
// {"cmd": "<コマンド>", "dir": "<ディレクトリ>"} も受け、最上位の "dir" は全ゲートの既定（ゲートの dir が優先）。
// dir はリポジトリのルートからの相対パスで、'..'・絶対パス・'~'・実在しない・リンクで外へ出るものは undeclared で止まる。
// 記録（outputs.quality.gates.gates.<名前>.dir）に実行したディレクトリが残る。

// dirMakefile は、そのディレクトリで実行されたときだけ通る Makefile（make はカレントの Makefile だけを読む）。
// 実行した場所を出力に出す。
const dirMakefile = "gate:\n\t@echo ran-in=$(notdir $(CURDIR))\n"

// commitDirMakefiles は web/ と api/ に Makefile を置いて origin/main へ push する（ルートには Makefile を置かない）。
func commitDirMakefiles(t *testing.T, f *ticketFixture) {
	t.Helper()
	commitFile(t, f.repo, "web/Makefile", dirMakefile)
	commitFile(t, f.repo, "api/Makefile", dirMakefile)
	git(t, f.repo, "push", "-q", "origin", "main")
}

func gateDir(t *testing.T, gates map[string]any, name string) any {
	t.Helper()
	inner, _ := gates["gates"].(map[string]any)
	g, ok := inner[name].(map[string]any)
	if !ok {
		t.Fatalf("no gate %s in %v", name, gates)
	}
	return g["dir"]
}

// {"test": {"cmd": "make gate", "dir": "web"}} は web/ で実行され、記録の dir は web。最上位の dir は既定になり、
// ゲートの dir が優先される。文字列だけの宣言はルートで実行され、記録の dir は "."。
func TestTicketQualityRunsEachGateInItsDeclaredDirectory(t *testing.T) {
	for _, c := range []struct {
		name, decl string
		want       map[string]any // ゲート → 記録の dir（実行しないゲートは nil）
	}{
		{"gate dir", `{"test": {"cmd": "make gate", "dir": "web"}}`, map[string]any{"test": "web", "lint": nil}},
		{"top-level default and gate override", `{"dir": "web", "lint": "make gate", "test": {"cmd": "make gate", "dir": "api"}}`,
			map[string]any{"lint": "web", "test": "api", "typecheck": nil}},
		{"string only runs at the root", `{"lint": "true", "test": "echo root"}`, map[string]any{"lint": ".", "test": "."}},
	} {
		t.Run(c.name, func(t *testing.T) {
			f := newTicketFixture(t)
			f.write("checks.1", check("test", "pass"))
			f.write("checks", check("test", "pass"))
			commitDirMakefiles(t, f)
			declareQualityGate(t, f.repo, c.decl)

			out, errOut, code := f.h.run("run", "--input", "issue=42", "--workflow-dir", abs(t, repoWorkflows), "--scripts-dir", abs(t, repoScripts), "ticket")
			if code != ExitWaiting {
				t.Fatalf("run exit %d\n%s\n%s", code, out, errOut)
			}
			v := decode[statusView](t, out)
			q := qualityOf(t, v)
			if q.Result != "pass" || strings.Contains(stepSeq(v), "quality:fail") {
				t.Fatalf("quality = %+v steps %s\n%s", q, stepSeq(v), errOut)
			}
			for gate, want := range c.want {
				if got := gateDir(t, q.Gates, gate); got != want {
					t.Errorf("gates.%s.dir = %v, want %v", gate, got, want)
				}
			}
		})
	}
}

// make gate はルートに Makefile が無いので、dir の指定が効いていなければ落ちる（上の試験が「実行した場所」を確かめていることの裏付け）。
// 落ちた出力に、実行した場所が出ないことも確かめる。
func TestTicketQualityWithoutDirRunsAtTheRootAndFails(t *testing.T) {
	f := newTicketFixture(t)
	commitDirMakefiles(t, f)
	declareQualityGate(t, f.repo, `{"test": "make gate"}`)
	for n := 6; n <= 9; n += 2 {
		respond(t, f.fdir, n, 0, claudeStructured(map[string]any{"outcome": "pass", "summary": "fixed", "deviation_report": "", "self_review": "complete"}, 5.5+float64(n)))
		respond(t, f.fdir, n+1, 0, claudeStructured(map[string]any{"outcome": "committed", "commit_sha": "x", "summary": "committed"}, 6+float64(n)))
	}
	out, errOut, code := f.h.run("run", "--input", "issue=42", "--workflow-dir", abs(t, repoWorkflows), "--scripts-dir", abs(t, repoScripts), "ticket")
	if code != ExitFailed {
		t.Fatalf("run exit %d\n%s\n%s", code, out, errOut)
	}
	v := decode[statusView](t, out)
	if q := qualityOf(t, v); v.Reason != "quality_gate_red" || q.Result != "fail" || gateDir(t, q.Gates, "test") != "." {
		t.Fatalf("reason %s quality %+v", v.Reason, q)
	}
}

// dir の違反（'..'・絶対パス・'~'・リポジトリの外を指すリンク・実在しない・空）と形の違う宣言は、どのゲートも実行せずに
// undeclared で止まり、PR を作らない。message に理由が出る。
func TestTicketQualityRejectsABadDirectory(t *testing.T) {
	outside := t.TempDir()
	for _, c := range []struct{ name, decl, msg string }{
		{"dot-dot", `{"test": {"cmd": "make gate", "dir": "../web"}}`, "'..'"},
		{"dot-dot inside", `{"test": {"cmd": "make gate", "dir": "web/../api"}}`, "'..'"},
		{"absolute", `{"test": {"cmd": "make gate", "dir": "` + outside + `"}}`, "absolute path"},
		{"tilde", `{"dir": "~/web", "test": "make gate"}`, "'~'"},
		{"missing", `{"test": {"cmd": "make gate", "dir": "nope"}}`, "does not exist"},
		{"link outside", `{"test": {"cmd": "make gate", "dir": "out"}}`, "outside the repository root"},
		{"empty", `{"test": {"cmd": "make gate", "dir": ""}}`, "empty"},
		{"dir not a string", `{"test": {"cmd": "make gate", "dir": 1}}`, "宣言の形になっていない"},
		{"top-level dir not a string", `{"dir": ["web"], "test": "make gate"}`, "宣言の形になっていない"},
		{"object without cmd", `{"test": {"dir": "web"}}`, "宣言の形になっていない"},
		{"unknown key in a gate", `{"test": {"cmd": "make gate", "cwd": "web"}}`, "宣言の形になっていない"},
	} {
		t.Run(c.name, func(t *testing.T) {
			f := newTicketFixture(t)
			// 実行されたら外に印を残す Makefile（拒否された宣言では、どのゲートも動かないことを確かめる）。
			marker := filepath.Join(outside, "ran-"+strings.ReplaceAll(c.name, " ", "-"))
			mk := "gate:\n\t@touch " + marker + "\n"
			commitFile(t, f.repo, "web/Makefile", mk)
			commitFile(t, f.repo, "api/Makefile", mk)
			if err := os.Symlink(outside, filepath.Join(f.repo, "out")); err != nil {
				t.Fatal(err)
			}
			git(t, f.repo, "add", "out")
			git(t, f.repo, "commit", "-q", "-m", "a link to the outside")
			git(t, f.repo, "push", "-q", "origin", "main")
			declareQualityGate(t, f.repo, c.decl)

			out, errOut, code := f.h.run("run", "--input", "issue=42", "--workflow-dir", abs(t, repoWorkflows), "--scripts-dir", abs(t, repoScripts), "ticket")
			if code != ExitFailed {
				t.Fatalf("run exit %d\n%s\n%s", code, out, errOut)
			}
			v := decode[statusView](t, out)
			q := qualityOf(t, v)
			if v.Reason != "quality_gate_undeclared" || q.Result != "undeclared" || q.Gates != nil || !strings.Contains(q.Message, c.msg) {
				t.Fatalf("reason %s quality %+v", v.Reason, q)
			}
			if _, err := os.Stat(marker); err == nil {
				t.Errorf("a gate ran although the declaration was rejected")
			}
			if _, err := os.Stat(filepath.Join(f.ghDir, "create.count")); err == nil {
				t.Errorf("a PR was opened although the declaration was rejected")
			}
		})
	}
}

// home の宣言（#433）でも同じ形が使える: 宛先に宣言が無く、home の {"dir": "web", "test": "make gate"} で web/ で実行される。
func TestTicketQualityHomeDeclarationAcceptsDir(t *testing.T) {
	f, home := homeDeclFixture(t)
	commitFile(t, f.repo, "web/Makefile", dirMakefile)
	git(t, f.repo, "push", "-q", "origin", "main")
	writeFile(t, filepath.Join(home, "quality-gate.json"), `{"dir": "web", "test": "make gate"}`+"\n")

	out, errOut, code := f.h.run("run", "--input", "issue=42", "--workflow-dir", abs(t, repoWorkflows), "--scripts-dir", abs(t, repoScripts), "ticket")
	if code != ExitWaiting {
		t.Fatalf("run exit %d\n%s\n%s", code, out, errOut)
	}
	v := decode[statusView](t, out)
	q := homeQualityOf(t, v)
	if q.Result != "pass" || q.Declaration.Source != "home" || strings.Contains(stepSeq(v), "quality:fail") {
		t.Fatalf("quality = %+v steps %s\n%s", q, stepSeq(v), errOut)
	}
	if got := gateDir(t, q.Gates, "test"); got != "web" {
		t.Fatalf("gates.test.dir = %v, want web", got)
	}
}
