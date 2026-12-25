#!/usr/bin/env python3
"""Reads the balancing bot's movement traces (--moves, BalanceMoveTrace;
docs/balance-bot-design.md §9) and finds stuck units. Stdlib only.

    moves.py balance_moves/                      # every stuck episode, longest first
    moves.py balance_moves/ --out stuck.md       # the same as a Markdown file
    moves.py balance_moves/ --run base-coast-3-normal-balanced --unit 41
                                                 # one unit's every line, in order

Takes trace files (<run id>.jsonl), folders of them, or a .zip of them (the CI
artifact as downloaded). The summary: per run, how many decisions and stuck
episodes; the stuck episodes, longest first (still stuck at the end counts to
the end); and where they come from, by unit kind and by the code that made the
unit's last decision.
"""
import argparse
import collections
import io
import json
import sys
import zipfile
from pathlib import Path


def traces(paths):
    """(run id, iterator of lines) for every trace named or found in paths."""
    for p in map(Path, paths):
        if p.is_dir():
            for f in sorted(p.rglob("*.jsonl")):
                yield f.stem, f.open(encoding="utf-8")
        elif p.suffix == ".zip":
            z = zipfile.ZipFile(p)
            for n in sorted(z.namelist()):
                if n.endswith(".jsonl"):
                    yield Path(n).stem, io.TextIOWrapper(z.open(n), encoding="utf-8")
        else:
            yield p.stem, p.open(encoding="utf-8")


def parse(lines):
    for i, line in enumerate(lines):
        line = line.strip()
        if not line:
            continue
        try:
            yield json.loads(line)
        except ValueError:
            print(f"bad line {i + 1} skipped", file=sys.stderr)


def kind_family(k):
    return k.split("#")[0]


def unit_kind(ep):
    return kind_family(ep["k"])


def last_decision_code(ep):
    """The code that made the unit's last decision: the first link of its "by" chain."""
    return ep.get("by", "").split(" < ")[0] or "(none)"


def summarise(paths, top, min_seconds):
    runs = []
    episodes = []
    for run, lines in traces(paths):
        open_eps = {}
        info = {"run": run, "decisions": 0, "units": 0, "stuck": 0, "still": 0, "end": None, "complete": False}
        last_t = 0.0
        for d in parse(lines):
            e = d.get("e")
            last_t = max(last_t, float(d.get("t", 0.0)))
            if e == "move":
                info["decisions"] += 1
                info["units"] = max(info["units"], d["u"])
            elif e == "stuck":
                info["stuck"] += 1
                open_eps[d["u"]] = dict(d, run=run, end=None, how="")
            elif e == "unstuck":
                ep = open_eps.pop(d["u"], None)
                if ep:
                    ep["end"] = d["t"]
                    ep["how"] = d["how"]
                    ep["for"] = d["after"]
                    episodes.append(ep)
            elif e == "end":
                info["complete"] = True
                info["still"] = d.get("still_stuck", 0)
        for ep in open_eps.values():
            ep["how"] = "still stuck at the end" if info["complete"] else "trace ends (run cut off?)"
            ep["for"] = round(last_t - float(ep["since"]), 1)
            episodes.append(ep)
        runs.append(info)
    episodes = [ep for ep in episodes if ep["for"] >= min_seconds]
    episodes.sort(key=lambda ep: -ep["for"])

    out = ["# Stuck units in the movement traces", ""]
    decisions = sum(r["decisions"] for r in runs)
    still_stuck = sum(1 for ep in episodes if ep["how"] == "still stuck at the end")
    out.append(f"{len(runs)} run(s), {decisions} decisions, {len(episodes)} stuck episode(s) of at "
               f"least {min_seconds:g} s ({still_stuck} still stuck at the end).")
    out += [
        "",
        "## Runs",
        "",
        "| run | decisions | units | stuck | still stuck | trace |",
        "|---|---:|---:|---:|---:|---|",
    ]
    for r in sorted(runs, key=lambda r: (-r["stuck"], r["run"])):
        trace = "complete" if r["complete"] else "cut off"
        out.append(f'| {r["run"]} | {r["decisions"]} | {r["units"]} | {r["stuck"]} | {r["still"]} | {trace} |')
    groupings = (
        ("By unit kind", unit_kind),
        ("By the code of the last decision", last_decision_code),
    )
    for title, key in groupings:
        groups = collections.defaultdict(list)
        for ep in episodes:
            groups[key(ep)].append(ep)
        out += [
            "",
            "## " + title,
            "",
            "| | episodes | halted | replanning | total s | longest s |",
            "|---|---:|---:|---:|---:|---:|",
        ]
        for g, eps in sorted(groups.items(), key=lambda kv: -sum(ep["for"] for ep in kv[1])):
            halted = sum(ep["why"] == "halted" for ep in eps)
            replanning = sum(ep["why"] == "replanning" for ep in eps)
            total = sum(ep["for"] for ep in eps)
            longest = max(ep["for"] for ep in eps)
            out.append(f"| {g} | {len(eps)} | {halted} | {replanning} | {total:.0f} | {longest:.0f} |")
    out += [
        "",
        "## Longest episodes" + (f" (first {top})" if len(episodes) > top else ""),
        "",
        "`moves.py <traces> --run RUN --unit U` prints a unit's whole history.",
        "",
        "| run | unit | kind | state | why | from s | for s | wave | at | going to | paths in window | ended "
        "| last decision by |",
        "|---|---:|---|---|---|---:|---:|---:|---|---|---:|---|---|",
    ]
    for ep in episodes[:top]:
        out.append(f'| {ep["run"]} | {ep["u"]} | {ep["k"]} | {ep.get("s", "")} | {ep["why"]} | '
                   f'{float(ep["since"]):.0f} | {ep["for"]:.0f} | {ep.get("w", 0)} | {ep.get("at")} | {ep.get("to")} | '
                   f'{ep.get("d", 0)} | {ep["how"]} | `{ep.get("by", "")}` |')
    return "\n".join(out) + "\n"


def history(paths, run, unit):
    found = False
    for r, lines in traces(paths):
        if r != run:
            continue
        found = True
        for d in parse(lines):
            if d.get("u") == unit:
                print(json.dumps(d))
    if not found:
        sys.exit(f"no trace for run {run}")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("paths", nargs="+", help="trace files, folders of them or a .zip")
    ap.add_argument("--out", help="write the summary to this file (default: print it)")
    ap.add_argument("--top", type=int, default=200, help="longest episodes listed (default 200)")
    ap.add_argument("--min-seconds", type=float, default=0.0, help="leave out shorter episodes")
    ap.add_argument("--run", help="with --unit: the run id (the trace's file name)")
    ap.add_argument("--unit", type=int, help="print every line of this unit (needs --run)")
    args = ap.parse_args()
    if args.unit is not None:
        if not args.run:
            sys.exit("--unit needs --run")
        history(args.paths, args.run, args.unit)
        return
    text = summarise(args.paths, args.top, args.min_seconds)
    if args.out:
        Path(args.out).write_text(text, encoding="utf-8")
    else:
        sys.stdout.write(text)


if __name__ == "__main__":
    main()
