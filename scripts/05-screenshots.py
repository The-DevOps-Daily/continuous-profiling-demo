#!/usr/bin/env python3
"""Stage 5: screenshots for the post, from the measured runs.

1. Parca UI, table view sorted by cumulative time, for one agent-on run of each version.
   (Parca 0.30.1's icicle panel rendered blank in headless Chromium for us; the table renders.)
2. A flame graph of the merged Parca profile (results/profiles/parca-<v>.pb.gz, exported from
   Parca's API by stage 4), drawn by `go tool pprof -http`.

Needs Playwright + Pillow in /opt/pw (see README).
Usage: /opt/pw/bin/python scripts/05-screenshots.py [rep]
Output: results/screenshots/*.webp
"""
import datetime as dt, json, os, subprocess, sys, time, urllib.parse
from playwright.sync_api import sync_playwright
from PIL import Image

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
rep = sys.argv[1] if len(sys.argv) > 1 else "5"
out = f"{root}/results/screenshots"
os.makedirs(out, exist_ok=True)

def ms(ts):
    return int(dt.datetime.strptime(ts, "%Y-%m-%dT%H:%M:%S.%fZ").replace(tzinfo=dt.timezone.utc).timestamp() * 1000)

def save(page, name, clip=None):
    png = f"{out}/{name}.png"
    page.screenshot(path=png, clip=clip)
    Image.open(png).convert("RGB").save(f"{out}/{name}.webp", "WEBP", quality=88)

with sync_playwright() as p:
    browser = p.chromium.launch(channel="chromium")
    page = browser.new_page(viewport={"width": 1600, "height": 1500})
    for v in ("before", "after"):
        run = json.load(open(f"{root}/results/runs/r{rep}-{v}-agent-on.json"))
        q = f'parca_agent:samples:count:cpu:nanoseconds:delta{{comm="ingest-{v}"}}'
        a, b = ms(run["start"]), ms(run["end"])
        params = {"expression_a": q, "from_a": a - 30000, "to_a": b + 30000, "time_selection_a": "relative:hour|1",
                  "merge_from_a": a * 1_000_000, "merge_to_a": b * 1_000_000,  # merge range is in ns
                  "selection_a": q, "dashboard_items": "table"}
        page.goto("http://127.0.0.1:7070/?" + urllib.parse.urlencode(params), wait_until="networkidle")
        page.wait_for_timeout(3000)
        close = page.get_by_role("button", name="Close")
        if close.count():  # the "What's new" dialog on first visit
            close.first.click()
        page.wait_for_timeout(4000)
        page.get_by_text("Cumulative", exact=True).first.click()  # sort by cumulative, descending
        page.wait_for_timeout(1500)
        save(page, f"parca-table-{v}", clip={"x": 0, "y": 0, "width": 1600, "height": 1500})
        print("parca table", v, run["id"])

    for v in ("before", "after"):
        port = 8091 if v == "before" else 8092
        srv = subprocess.Popen(["/usr/local/go/bin/go", "tool", "pprof", f"-http=127.0.0.1:{port}", "-no_browser",
                                f"{root}/results/profiles/parca-{v}.pb.gz"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        time.sleep(6)
        page.set_viewport_size({"width": 1600, "height": 900})
        page.goto(f"http://127.0.0.1:{port}/ui/flamegraph", wait_until="networkidle")
        page.wait_for_timeout(3000)
        save(page, f"flamegraph-{v}")
        srv.terminate()
        print("flamegraph", v)
    browser.close()
