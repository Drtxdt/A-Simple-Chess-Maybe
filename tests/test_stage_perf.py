"""Offline calibration checks. These are synthetic rows, never gameplay results."""
import sys
from pathlib import Path
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from stage_perf import align, measure_segment, stats, renderer_cache
from tempfile import TemporaryDirectory


def example(lag=1, scale=1_000_000):
    draws = []
    views = []
    for i in range(50):
        t = 10000 * i
        draws.append({"begin_us": t, "end_us": t + 3000, "stage": "cook",
                      "anim_s": i / 60, "anim_duration_s": 2, "coda": "",
                      "waiting": i >= 40, "setup_ms": .5, "callback_us": 1,
                      "quick": False, "qa_mode": False, "node": 6, "cue": 1})
        views.append({"begin_us": t + 500, "end_us": t + 1000 + i * 10, "rd_frame": i,
                      "read_us": t + 30000, "reported_cpu_ms": .5 + .01 * (i - lag),
                      "reported_gpu_ms": 1 + .05 * (i - lag), "gpu_delta": scale * (1 + .05 * i)})
    return draws, views


class Tests(unittest.TestCase):
    def test_warm_paths_do_not_copy_books(self):
        with TemporaryDirectory() as directory:
            root = Path(directory)
            for name in ("appdata/TheLastCourtesy/vulkan", "local/TheLastCourtesy/shader_cache",
                         "appdata/TheLastCourtesy/qa_06", "appdata/other"):
                (root / name).mkdir(parents=True)
                (root / name / "fixture").write_bytes(b"demo")
            paths = renderer_cache(root)
            self.assertEqual(set(paths), {"appdata/TheLastCourtesy/vulkan", "local/TheLastCourtesy/shader_cache"})
            self.assertTrue(all((root / relative).is_dir() for relative in paths))

    def test_known_lag(self):
        for lag in (0, 1, 2):
            for scale in (1_000, 1_000_000):
                a, b = example(lag, scale)
                result = align(a, b)
                self.assertTrue(result["valid"])
                self.assertEqual(result["lag"], lag)
                self.assertEqual(result["rd_units_per_ms"], scale)
                self.assertEqual(result["mapped"], 50 - lag)
                self.assertEqual(a[22]["gpu_ms"], 2.1)
                self.assertEqual(a[22]["cpu_ms"], .72)

    def test_disagree(self):
        a, b = example()
        for row in b:
            row["reported_gpu_ms"] += .2
        self.assertFalse(align(a, b)["valid"])
        self.assertFalse(any("gpu_ms" in row for row in a))

    def test_draw_boundaries(self):
        a, b = example()
        for row in a:
            row["end_us"] = row["begin_us"] + 200
        self.assertFalse(align(a, b)["valid"])
        self.assertFalse(any("gpu_ms" in row for row in a))

    def test_missing(self):
        self.assertFalse(align([], [])["valid"])
        self.assertEqual(stats([]), {"count": 0})

    def test_held(self):
        a, b = example()
        self.assertTrue(align(a, b)["valid"])
        segment = measure_segment("cook", 0, 500_000, a, [], [])
        self.assertEqual(segment["draws"], 50)
        self.assertEqual(segment["active_only"]["draws"], 40)
        self.assertEqual(segment["frame_tags"]["waiting"], 10)
        self.assertEqual(segment["root_gpu_ms"]["count"], 49)
        self.assertEqual(segment["active_only"]["root_gpu_ms"]["count"], 40)
        self.assertEqual(segment["interval_ms"]["count"], 49)
        self.assertIsNone(segment["memory"]["video_peak_bytes"])


if __name__ == "__main__":
    unittest.main()
