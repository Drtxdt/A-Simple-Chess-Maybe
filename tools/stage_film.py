"""Encode only complete fixed-clock takes. Verify frame counts and the silent stream."""
from pathlib import Path
import argparse, hashlib, json, subprocess

ROOT = Path(__file__).resolve().parents[1]
def read(p): return json.loads(p.read_text(encoding="utf8"))
def sha(p): return hashlib.sha256(p.read_bytes()).hexdigest()
def encode(tag):
    src = (ROOT/"tests/output"/tag).resolve()
    assert src.is_relative_to(ROOT/"tests/output")
    report, source = read(src/"report.json"), read(src/"source.json")
    assert not report["failures"] and not report["qa_mode"] and report["film"] and not source["engine"]
    result = {}
    for take, cut in report["film"].items():
        seq = src/take
        frames = sorted(seq.glob("*.jpg"))
        assert len(frames) == cut['frames'] and all(p.stem == f'{i:05}' for i,p in enumerate(frames))
        movie = src/(take+".mp4")
        subprocess.run(["ffmpeg","-hide_banner","-loglevel","error","-n","-framerate",str(report["fps"]),
            "-i",str(seq/"%05d.jpg"),"-an","-c:v","libx264","-threads","5","-pix_fmt","yuv420p","-crf","18",
            "-preset","medium","-movflags","+faststart",str(movie)],check=True)
        streams = json.loads(subprocess.check_output(["ffprobe","-loglevel","error","-count_frames","-show_streams",
            "-of","json",str(movie)]))["streams"]
        assert len(streams)==1
        s=streams[0]
        assert s["codec_type"]=="video" and int(s["nb_read_frames"])==len(frames)
        assert s["r_frame_rate"]==str(report["fps"])+"/1" and report["viewport"]==[s["width"],s["height"]]
        result[take]=dict(cut, fps=report["fps"], bytes=movie.stat().st_size,sha256=sha(movie),
            seconds=float(s["duration"]),size=report["viewport"])
        print(take,len(frames),s["duration"],movie.stat().st_size,flush=True)
    (src/"films.json").write_text(json.dumps(dict(source=source,clips=result),ensure_ascii=False,indent=2)+"\n",encoding="utf8")
if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("tags",nargs="+")
    for name in parser.parse_args().tags: encode(name)
