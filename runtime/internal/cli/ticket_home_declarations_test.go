package cli

import (
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

// 宣言を利用者の home から読む（#433）: PR の宛先に .claude-harness/quality-gate.json が無いときだけ、
// <根>/<owner>/<repo>/quality-gate.json を読む（<根> は HARNESS_HOME_DECLARATIONS_DIR、<owner>/<repo> は origin の URL から）。
// run の始めに home の宣言の sha256 を控え、run の途中で変わったら読む段が止まる。

// homeDeclFixture は、宛先に宣言の無いリポジトリと、home の宣言の置き場（一時ディレクトリ）を作る。origin の URL を GitHub の形
// （https://github.com/acme/widget.git）にし、取得・push は insteadOf で手元の bare へ向ける。
func homeDeclFixture(t *testing.T) (*ticketFixture, string) {
	t.Helper()
	root := t.TempDir()
	f := newTicketFixture(t, "HARNESS_HOME_DECLARATIONS_DIR="+root)
	git(t, f.repo, "rm", "-q", ".claude-harness/quality-gate.json")
	git(t, f.repo, "commit", "-q", "-m", "drop the declaration")
	git(t, f.repo, "push", "-q", "origin", "main")
	git(t, f.repo, "config", "url."+f.origin+".insteadOf", "https://github.com/acme/widget.git")
	git(t, f.repo, "remote", "set-url", "origin", "https://github.com/acme/widget.git")
	f.write("checks.1", check("test", "pass"))
	f.write("checks", check("test", "pass"))
	return f, filepath.Join(root, "acme", "widget")
}

type homeQualityOutput struct {
	Result      string `json:"result"`
	CommitSHA   string `json:"commit_sha"`
	Declaration struct {
		Source, Path, Ref, Commit, Sha256 string
	} `json:"declaration"`
	Gates   map[string]any `json:"gates"`
	Message string         `json:"message"`
}

func homeQualityOf(t *testing.T, v statusView) homeQualityOutput {
	t.Helper()
	raw, ok := v.Unit("main").Outputs["quality"]
	if !ok {
		t.Fatalf("no output of quality in status: %v", v.Unit("main").Outputs)
	}
	var q homeQualityOutput
	if err := json.Unmarshal(raw, &q); err != nil {
		t.Fatal(err)
	}
	return q
}

func sha256Hex(b []byte) string {
	s := sha256.Sum256(b)
	return hex.EncodeToString(s[:])
}

// リポジトリに .claude-harness/ が無くても、home に置いた quality-gate.json で quality が fail と pass を返す。fail は fix へ
// 差し戻し、直した後の quality は pass になる。記録の declaration は source: home・home の絶対パス・その sha256。
func TestTicketQualityReadsTheHomeDeclarationWhenTheBaseHasNone(t *testing.T) {
	f, home := homeDeclFixture(t)
	marker := filepath.Join(t.TempDir(), "gate-ran-once")
	commitFile(t, f.repo, "Makefile", "gate:\n\t@if [ -f \"$(MARKER)\" ]; then echo gate passed; else touch \"$(MARKER)\"; echo 'widget gate failed: TestWidget'; exit 1; fi\n")
	git(t, f.repo, "push", "-q", "origin", "main")
	decl := []byte(`{"test": "make gate MARKER=` + marker + `"}` + "\n")
	writeFile(t, filepath.Join(home, "quality-gate.json"), string(decl))
	if _, err := os.Stat(filepath.Join(f.repo, ".claude-harness")); err == nil {
		t.Fatal("the repository still has .claude-harness/")
	}

	out, errOut, code := f.h.run("run", "--input", "issue=42", "--workflow-dir", abs(t, repoWorkflows), "--scripts-dir", abs(t, repoScripts), "ticket")
	if code != ExitWaiting {
		t.Fatalf("run exit %d\n%s\n%s", code, out, errOut)
	}
	v := decode[statusView](t, out)
	if got := stepSeq(v); !strings.Contains(got, "quality:fail fix:pass") || !strings.HasSuffix(got, "quality:pass publish:opened ci:green") {
		t.Fatalf("steps: %s", got)
	}
	if in := readFile(t, filepath.Join(f.fdir, "calls", "4.stdin")); !strings.Contains(in, "widget gate failed: TestWidget") {
		t.Errorf("the fix step did not receive the failure of the home quality gate:\n%s", in)
	}
	q := homeQualityOf(t, v)
	if q.Result != "pass" || q.Declaration.Source != "home" || q.Declaration.Path != filepath.Join(home, "quality-gate.json") ||
		q.Declaration.Sha256 != sha256Hex(decl) || q.Declaration.Ref != "origin/main" || q.Declaration.Commit != git(t, f.repo, "rev-parse", "origin/main") {
		t.Fatalf("quality = %+v", q)
	}
}

// 宛先と home の両方に宣言があると、宛先が使われる（home の {"test": "false"} は読まない）。記録は今までの形に source: base を足しただけ。
func TestTicketQualityPrefersTheBaseDeclarationOverTheHome(t *testing.T) {
	f, home := homeDeclFixture(t)
	declareQualityGate(t, f.repo, `{"test": "true"}`)
	writeFile(t, filepath.Join(home, "quality-gate.json"), `{"test": "false"}`+"\n")

	out, errOut, code := f.h.run("run", "--input", "issue=42", "--workflow-dir", abs(t, repoWorkflows), "--scripts-dir", abs(t, repoScripts), "ticket")
	if code != ExitWaiting {
		t.Fatalf("run exit %d\n%s\n%s", code, out, errOut)
	}
	v := decode[statusView](t, out)
	q := homeQualityOf(t, v)
	if q.Result != "pass" || q.Declaration.Source != "base" || q.Declaration.Path != ".claude-harness/quality-gate.json" || strings.Contains(stepSeq(v), "quality:fail") {
		t.Fatalf("quality = %+v steps %s", q, stepSeq(v))
	}
}

// run の途中（実装の子が動いている間）に home の宣言を書き換えると、次に読む quality が結果を記録せずに step_error で止まる。
// 控えは run を始めたときに run ディレクトリの declarations/home.json に書かれている。
func TestTicketQualityStopsWhenTheHomeDeclarationChangesDuringTheRun(t *testing.T) {
	for _, c := range []struct{ name, start, during string }{
		{"changed", `{"test": "make check-everything"}`, `{"test": "true"}`},
		{"appeared", "", `{"test": "true"}`},
	} {
		t.Run(c.name, func(t *testing.T) {
			f, home := homeDeclFixture(t)
			file := filepath.Join(home, "quality-gate.json")
			if c.start != "" {
				writeFile(t, file, c.start+"\n")
			}
			// 偽の claude の 2 回目（implement）が、応答を返す前に home の宣言を書き換える。
			writeFile(t, filepath.Join(f.fdir, "responses", "2.run"), "mkdir -p '"+home+"' && printf '%s\\n' '"+c.during+"' > '"+file+"'\n")

			out, errOut, code := f.h.run("run", "--input", "issue=42", "--workflow-dir", abs(t, repoWorkflows), "--scripts-dir", abs(t, repoScripts), "ticket")
			if code != ExitFailed {
				t.Fatalf("run exit %d\n%s\n%s", code, out, errOut)
			}
			v := decode[statusView](t, out)
			if _, ok := v.Unit("main").Outputs["quality"]; ok || v.Reason != "step_error" || !strings.HasSuffix(stepSeq(v), "quality:step_error") {
				t.Fatalf("reason %s steps %s outputs %v", v.Reason, stepSeq(v), v.Unit("main").Outputs)
			}
			if !strings.Contains(out, "changed during the run") {
				t.Errorf("the reason does not say the home declaration changed:\n%s", out)
			}
			if _, err := os.Stat(filepath.Join(f.ghDir, "create.count")); err == nil {
				t.Errorf("a PR was opened although the home declaration changed during the run")
			}
		})
	}
}

// CI の運用の宣言（ci.json）も同じ順で読む: 宛先に無ければ home の {"trigger": "after-merge"} で ci は CI を待たずに skipped。
// run の途中で home の ci.json を書き換えると、ci は per-push に倒さずに step_error で止まる。
func TestTicketCIReadsTheHomeDeclarationAndStopsWhenItChanges(t *testing.T) {
	t.Run("home after-merge", func(t *testing.T) {
		f, home := homeDeclFixture(t)
		writeFile(t, filepath.Join(home, "quality-gate.json"), `{"test": "true"}`+"\n")
		writeFile(t, filepath.Join(home, "ci.json"), `{"trigger": "after-merge"}`+"\n")
		f.write("checks.1", "[]")
		f.write("checks", "[]")
		out, errOut, code := f.h.run("run", "--input", "issue=42", "--workflow-dir", abs(t, repoWorkflows), "--scripts-dir", abs(t, repoScripts), "ticket")
		if code != ExitWaiting {
			t.Fatalf("run exit %d\n%s\n%s", code, out, errOut)
		}
		v := decode[statusView](t, out)
		if c := ciOf(t, v); c.CI != "skipped" || ghChecksCalls(t, f.ghDir) != 0 {
			t.Fatalf("ci = %+v, checks calls %d, steps %s", c, ghChecksCalls(t, f.ghDir), stepSeq(v))
		}
	})
	t.Run("changed during the run", func(t *testing.T) {
		f, home := homeDeclFixture(t)
		writeFile(t, filepath.Join(home, "quality-gate.json"), `{"test": "true"}`+"\n")
		ci := filepath.Join(home, "ci.json")
		writeFile(t, ci, `{"trigger": "per-push"}`+"\n")
		// 偽の claude の 2 回目（implement）が、CI の待ちを飛ばす宣言へ書き換える。
		writeFile(t, filepath.Join(f.fdir, "responses", "2.run"), "printf '%s\\n' '{\"trigger\": \"after-merge\"}' > '"+ci+"'\n")
		out, errOut, code := f.h.run("run", "--input", "issue=42", "--workflow-dir", abs(t, repoWorkflows), "--scripts-dir", abs(t, repoScripts), "ticket")
		if code != ExitFailed {
			t.Fatalf("run exit %d\n%s\n%s", code, out, errOut)
		}
		v := decode[statusView](t, out)
		if v.Reason != "step_error" || !strings.HasSuffix(stepSeq(v), "quality:pass publish:opened ci:step_error") {
			t.Fatalf("reason %s steps %s", v.Reason, stepSeq(v))
		}
	})
}
