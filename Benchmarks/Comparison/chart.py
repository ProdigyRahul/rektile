#!/usr/bin/env python3
"""Draw the README latency chart from a published summary.csv."""
import argparse
import csv
from pathlib import Path

TASKS = [("split", "2", "Tile 2 windows"), ("split", "6", "Tile 6 windows"), ("split", "12", "Tile 12 windows"),
         ("apps", "6", "Tile 6 windows of 6 apps"), ("snap", "1", "Snap one window"),
         ("workspace", "2", "Switch workspaces and move windows")]
ORDER = ("Rektile", "Spaceman", "Spaceman Blood", "AeroSpace", "Rectangle")
THEMES = {
    "light": dict(ink="#191919", soft="#666666", rule="#c2c2c2", accent="#c8142c", rest="#b5b5b5"),
    "dark": dict(ink="#efefef", soft="#9c9c9c", rule="#474747", accent="#f03a4c", rest="#6e6e6e"),
}
WIDTH, LABEL, RIGHT = 760, 118, 70
TOP, HEAD, BAR, GAP, SPACE = 58, 24, 14, 6, 20


def bar(x, y, width, color):
    r = min(4, width)
    return (f'<path d="M{x} {y}h{width - r:.1f}a{r} {r} 0 0 1 {r} {r}v{BAR - 2 * r}'
            f'a{r} {r} 0 0 1 -{r} {r}h-{width - r:.1f}z" fill="{color}"/>')


def chart(rows, theme):
    c = THEMES[theme]
    values = {(r["case"], r["windows"], r["product"]): float(r["p50_ms"]) for r in rows}
    scale = (WIDTH - LABEL - RIGHT) / max(values.values())
    body, spoken, y = [], [], TOP
    for case, count, title in TASKS:
        found = [(p, values[case, count, p]) for p in ORDER if (case, count, p) in values]
        body.append(f'<text x="0" y="{y + 12}" class="h">{title}</text>')
        y += HEAD
        start = y
        for product, value in found:
            lead = product == "Rektile"
            kind = "v b" if lead else "v"
            width = value * scale
            body.append(f'<text x="{LABEL - 10}" y="{y + 11}" class="n{" b" if lead else ""}">{product}</text>')
            body.append(bar(LABEL, y, width, c["accent" if lead else "rest"]))
            body.append(f'<text x="{LABEL + width + 8:.1f}" y="{y + 11}" class="{kind}">{value:.1f} ms</text>')
            y += BAR + GAP
        body.append(f'<path d="M{LABEL - .5} {start - 3}V{y - GAP + 3}" stroke="{c["rule"]}"/>')
        spoken.append(title + ": " + ", ".join(f"{p} {v:.1f} ms" for p, v in found))
        y += SPACE
    height = y - SPACE + 6
    return f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {WIDTH} {height}" width="{WIDTH}" height="{height}" role="img" aria-labelledby="t d">
<title id="t">Median time per action</title>
<desc id="d">{". ".join(spoken)}.</desc>
<style>
text{{font:13px -apple-system,BlinkMacSystemFont,"Segoe UI",Helvetica,Arial,sans-serif;fill:{c["ink"]}}}
.t{{font-size:16px;font-weight:600}}.h{{font-weight:600}}.s,.n{{fill:{c["soft"]}}}.n{{text-anchor:end}}
.b{{fill:{c["ink"]};font-weight:600}}
</style>
<text x="0" y="16" class="t">Median time per action</text>
<text x="0" y="36" class="s">Milliseconds until every window is in place. Shorter is better.</text>
{chr(10).join(body)}
</svg>
'''


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("summary", type=Path)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    with args.summary.open(newline="") as file:
        rows = list(csv.DictReader(file))
    args.out.mkdir(parents=True, exist_ok=True)
    for theme in THEMES:
        (args.out / f"latency-{theme}.svg").write_text(chart(rows, theme))


if __name__ == "__main__":
    main()
