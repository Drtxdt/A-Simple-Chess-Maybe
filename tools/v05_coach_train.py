"""Build offline court proposals from legal practice roots only. Never scores a cohort."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import argparse
import json
import subprocess
import os

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "builds/_verification/coach05/training"
COURT = ["e4h7 b7h7c " + s for s in ("h2g1","h2g2","h2g3","f7h6")]
INTRO = [
    "e4h7", "e4b7", "a2a1", "",
    "e4b7 h5g4 b7g2 g4f5 a2f2",
    "e4b7 h5g4 b7g2 g4f5 a2f2 e6f4h g2g4",
    "e4h7 b7h7c h2g3 h7g7 a2h2"
]


def run():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--jobs",type=int,default=3)
    parser.add_argument("--intro-only",action="store_true")
    parser.add_argument("--output",type=Path,default=OUT)
    args = parser.parse_args()
    os.environ.pop("OPENAI_API_KEY",None)
    out = args.output.resolve()
    out.mkdir(exist_ok=True,parents=True)
    binary = out / "court_search.exe"
    subprocess.run(["g++.exe","-std=c++17","-O3",ROOT/"tools/v05_coach_native.cpp","-o",binary],check=True)

    def expand(name,roots,budget,width,depth,count,base=None):
        root_file = out/f"{name}_roots.txt"
        root_file.write_text("\n".join(roots)+"\n",encoding="utf8")
        def shard(number):
            path=out/f"{name}_{number}.txt"
            cmd=[binary,root_file,path,str(budget),str(width),str(depth),str(number),str(count)]
            if base:cmd.append(base)
            subprocess.run(cmd,check=True)
            return path.read_text(encoding="utf8").splitlines()
        with ThreadPoolExecutor(max_workers=args.jobs) as threads:
            data=[line for chunk in threads.map(shard,range(count)) for line in chunk]
        entries=[]
        for row in data:
            history,proof,ms=row.split("|")
            entries.append({"prefix":history,"suffix":proof,"ms":int(ms)})
        lines=[(r["prefix"]+" "+r["suffix"]).strip() for r in entries if r["suffix"]]
        (out/f"{name}.json").write_text(json.dumps(entries,separators=(",",":")),encoding="utf8")
        proposals=out/f"{name}_proposals.txt"
        proposals.write_text("\n".join(lines)+"\n",encoding="utf8")
        print(name,len(lines),"/",len(entries),flush=True)
        return proposals

    first=expand("intro",INTRO,1200,32,1,1)
    if args.intro_only:return
    expand("practice",COURT,250,9,2,4,first)


if __name__ == "__main__":
    run()
