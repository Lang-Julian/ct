#!/usr/bin/env python3
"""Tests for gen-icons.py.   python3 -m unittest discover -s tests"""

import importlib.util
import os
import subprocess
import sys
import tempfile
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GEN = os.path.join(ROOT, "gen-icons.py")

spec = importlib.util.spec_from_file_location("gen_icons", GEN)
gen = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gen)

try:
    from PIL import Image
except ImportError:
    Image = None


def icon_name(task):
    fn = gen.match_icon(task)
    return fn.__name__.replace("_icon_", "") if fn else None


class Matching(unittest.TestCase):
    def test_whole_words(self):
        self.assertEqual(icon_name("deploy"), "rocket")
        self.assertEqual(icon_name("fix-login"), "bug")
        self.assertEqual(icon_name("k8s-debug"), "container")  # first word wins
        self.assertEqual(icon_name("api-review"), "api")

    def test_word_prefix(self):
        self.assertEqual(icon_name("deploying"), "rocket")
        self.assertEqual(icon_name("migrations"), "database")

    def test_joined_suffix(self):
        self.assertEqual(icon_name("mydb"), "database")

    def test_short_keywords_do_not_match_inside_words(self):
        # v1 drew a rocket for "mothership" ("ship") and a brush for "guide" ("ui").
        for name in ("mothership", "guide", "project", "harbor", "aurora"):
            self.assertIsNone(icon_name(name), name)

    def test_deterministic_colour(self):
        self.assertEqual(gen.hash_rgb("aurora"), gen.hash_rgb("aurora"))
        self.assertNotEqual(gen.hash_rgb("aurora"), gen.hash_rgb("aurore"))


class Cli(unittest.TestCase):
    def run_gen(self, *args):
        return subprocess.run([sys.executable, GEN, *args], capture_output=True, text=True)

    def test_rgb(self):
        out = self.run_gen("--rgb", "deploy").stdout.strip()
        self.assertEqual(out, "220;60;60")
        r, g, b = map(int, self.run_gen("--rgb", "my-app").stdout.split(";"))
        self.assertEqual((r, g, b), gen.hash_rgb("my-app"))


@unittest.skipIf(Image is None, "Pillow not installed")
class Rendering(unittest.TestCase):
    def test_generate_writes_stamped_png(self):
        with tempfile.TemporaryDirectory() as d:
            out = os.path.join(d, "x", "my-app.png")
            gen.generate("my-app", out)
            with Image.open(out) as im:
                self.assertEqual(im.size, (gen.W, gen.H))
                self.assertEqual(im.info.get("ct-icon"), gen.ICON_VERSION)
                alpha = im.getchannel("A")
                self.assertIsNotNone(alpha.getbbox())
                self.assertLessEqual(alpha.getextrema()[1], max(gen.SHAPE_ALPHA, gen.LABEL_ALPHA))
                # The watermark sits right of centre, clear of left-aligned output.
                left, _, right, _ = alpha.getbbox()
                self.assertGreater((left + right) / 2, gen.W * 0.6)

    def test_every_prebuilt_and_long_name_renders(self):
        for task in list(gen.PREBUILT) + ["ai-interaction-firewall", "a", "x" * 60]:
            img = gen.compose(task)
            self.assertIsNotNone(img.getchannel("A").getbbox(), task)

    def test_refresh_only_touches_ct_icons(self):
        with tempfile.TemporaryDirectory() as d:
            legacy = os.path.join(d, "old.png")
            Image.new("RGBA", (gen.W, gen.H), (0, 0, 0, 0)).save(legacy)
            mine = os.path.join(d, "photo.png")
            Image.new("RGBA", (640, 480), (1, 2, 3, 255)).save(mine)
            same_size = os.path.join(d, "logo.png")
            Image.new("RGBA", (gen.W, gen.H), (9, 9, 9, 255)).save(same_size)
            current = os.path.join(d, "new.png")
            gen.generate("new", current)
            before = os.path.getmtime(current)

            self.assertEqual(gen.refresh(d), ["old"])
            with Image.open(legacy) as im:
                self.assertEqual(im.info.get("ct-icon"), gen.ICON_VERSION)
            for path in (mine, same_size):
                with Image.open(path) as im:
                    self.assertIsNone(im.info.get("ct-icon"), path)
            self.assertEqual(os.path.getmtime(current), before)


if __name__ == "__main__":
    unittest.main()
