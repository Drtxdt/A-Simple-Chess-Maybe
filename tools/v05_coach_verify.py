"""Re-evaluate two frozen corpora on an imported Godot project. No user save is opened."""
from argparse import ArgumentParser
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from collections import Counter
import hashlib
import json
import os
import shutil
import subprocess
import time

ROOT = Path(__file__).resolve().parents[1]
ARCHIVE = ROOT/"docs/evidence/v05/coach"
OLD = Path("docs/evidence/v032/coach/frozen_256.json")
ENGINE = "D:/Godot_v4.7.2/Godot_v4.7.2-stable_win64_console.exe"


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def read(path):
    return json.loads(path.read_text(encoding="utf8"))


def save(path, data):
    path.write_text(json.dumps(data,ensure_ascii=False,indent=2),encoding="utf8")


def main():
    p=ArgumentParser(description=__doc__)
    p.add_argument("--project",type=Path,default=ROOT)
    p.add_argument("--label",required=True)
    p.add_argument("--engine",default=ENGINE)
    p.add_argument("--mode",choices=["old","freeze","court"],required=True)
    p.add_argument("--input",type=Path,help="Existing fixed court corpus; used in court mode.")
    p.add_argument("--jobs",type=int,default=2)
    args=p.parse_args()
    assert args.label and all(c.isalnum() or c=="_" for c in args.label)
    base=args.project.resolve()
    out=ARCHIVE/args.label
    out.mkdir(exist_ok=False)
    work=base/"tests/output"
    work.mkdir(exist_ok=True,parents=True)
    protocol=base/"docs/evidence/v05/coach/plan.json"
    plan=read(protocol)
    assert digest(protocol)==digest(ARCHIVE/"plan.json")
    version="v04" if args.mode=="old" else "v05"
    files=[protocol,base/OLD,*(base/"scripts/core").glob("*.gd")]
    files+=[base/f"assets/data/{n}" for n in ("coach_graph.json","coach_proofs_v04.json","coach_proofs_v05.json","kbnk.bin","krk.bin")]
    files+=[base/f"tests/{version}_coach_{n}.gd" for n in ("frozen","replay")]
    files+=[base/"tests/v05_coach_cohort.gd"]
    def fingerprints():
        return {str(f.relative_to(base).as_posix()):digest(f) for f in sorted(files)}
    start=fingerprints()
    assert digest(base/OLD)==plan["old_sha256"]
    result={"mode":args.mode,"source":start,"started_epoch":time.time(),"wrapper":digest(Path(__file__))}
    save(out/"started.json",result)
    def run(label,script,*flags):
        env=os.environ.copy()
        env.pop("OPENAI_API_KEY",None)
        app=base/"tests/runtime"/args.label/label
        app.mkdir(parents=True,exist_ok=True)
        env["APPDATA"]=str(app)
        env["LOCALAPPDATA"]=str(app)
        cmd=[args.engine,"--headless","--path",str(base),"--log-file",str(out/(label+".log")),
             "--script",f"res://tests/{script}.gd","--",*flags]
        proc=subprocess.run(cmd,env=env,cwd=base,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=2100)
        log=proc.stdout.decode("utf8","replace")
        print(label,proc.returncode,log[-480:],flush=True)
        if proc.returncode or "SCRIPT ERROR" in log or "ERROR:" in log:raise RuntimeError(label)
    if args.mode=="freeze":
        path=work/"court_frozen.json"
        if path.exists():raise FileExistsError(path)
        run("cohort","v05_coach_cohort")
        shutil.copyfile(path,out/path.name)
    elif args.mode=="court":
        path=args.input.resolve()
        assert digest(path)==read(path.parent/"verification.json")["corpus_sha256"]
    else:
        path=base/OLD
    data=read(path)
    assert len(data["cases"])==256 and len(set(r["id"] for r in data["cases"]))==256
    if args.mode!="old":
        assert not data["failures"] and not data["rescue_evaluated"] and data["seed"]==plan["seed"]
        assert data["attempts"]==len(data["rejected"])+256
        strata=Counter((r["evasion"],r["style"]) for r in data["cases"])
        assert len(strata)==32 and set(strata.values())=={8}
    result["corpus_sha256"]=digest(path)
    def evaluate(ms):
        name=f"{args.mode}_{ms}"
        raw=out/(name+".json")
        run(name,version+"_coach_frozen",f"--input={path.as_posix()}",f"--output={raw.as_posix()}",f"--budget={ms}")
        run(name+"_replay",version+"_coach_replay",f"--input={raw.as_posix()}")
        score=read(raw)
        check=read(out/(name+"_replay.json"))
        assert len(score["results"])==score["cases"]==check["cases"]==256
        assert score["in_place"]==check["in_place"] and not score["failures"] and not check["failures"]
        for row,cut in zip(score["results"],data["cases"]):
            assert row["id"]==cut["id"] and row["historical_moves"]==cut["moves"] and row["initial"]==cut["state"]
            assert row["intent"]==data["intent"] and row["decisions"]<=10 and not row["confirmed_recovery"]
            assert row["in_place"]==(row["outcome"]=="black_win")
        if args.mode=="old":assert len(score["preserved"])==6 and all(r["retained"] for r in score["preserved"])
        return {"budget_ms":ms,"wins":score["in_place"],"checked":check["cases"],
                "unplayed_alternatives":check["checked_unplayed_alternatives"],
                "failure_kind":dict(Counter(r["failure_kind"] for r in score["results"] if not r["in_place"])),
                "sha256":digest(raw)}
    if args.mode!="freeze":
        with ThreadPoolExecutor(max_workers=args.jobs) as pool:
            result["scores"]=list(pool.map(evaluate,plan["budgets_ms"]))
    result["finished_epoch"]=time.time()
    result["source_unchanged"]=start==fingerprints()
    result["corpus_unchanged"]=result["corpus_sha256"]==digest(path)
    save(out/"verification.json",result)
    assert result["source_unchanged"] and result["corpus_unchanged"]


if __name__=="__main__":
    main()
