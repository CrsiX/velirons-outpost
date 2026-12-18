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
            print("bad line %d skipped" % (i + 1), file=sys.stderr)


def kind_family(k):
    return k.split("#")[0]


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
    out.append("%d run(s), %d decisions, %d stuck episode(s) of at least %g s (%d still stuck at the end)." % (
        len(runs), sum(r["decisions"] for r in runs), len(episodes), min_seconds,
        sum(1 for ep in episodes if ep["how"] == "still stuck at the end")))
    out += ["", "## Runs", "", "| run | decisions | units | stuck | still stuck | trace |", "|---|---:|---:|---:|---:|---|"]
    for r in sorted(runs, key=lambda r: (-r["stuck"], r["run"])):
        out.append("| %s | %d | %d | %d | %d | %s |" % (r["run"], r["decisions"], r["units"], r["stuck"], r["still"],
                                                       "complete" if r["complete"] else "cut off"))
    for title, key in (("By unit kind", lambda ep: kind_family(ep["k"])), ("By the code of the last decision", lambda ep: ep.get("by", "").split(" < ")[0] or "(none)")):
        groups = collections.defaultdict(list)
        for ep in episodes:
            groups[key(ep)].append(ep)
        out += ["", "## " + title, "", "| | episodes | halted | replanning | total s | longest s |", "|---|---:|---:|---:|---:|---:|"]
        for g, eps in sorted(groups.items(), key=lambda kv: -sum(ep["for"] for ep in kv[1])):
            out.append("| %s | %d | %d | %d | %.0f | %.0f |" % (g, len(eps), sum(ep["why"] == "halted" for ep in eps),
                                                            sum(ep["why"] == "replanning" for ep in eps),
                                                            sum(ep["for"] for ep in eps), max(ep["for"] for ep in eps)))
    out += ["", "## Longest episodes" + (" (first %d)" % top if len(episodes) > top else ""), "",
            "`moves.py <traces> --run RUN --unit U` prints a unit's whole history.", "",
            "| run | unit | kind | state | why | from s | for s | wave | at | going to | paths in window | ended | last decision by |",
            "|---|---:|---|---|---|---:|---:|---:|---|---|---:|---|---|"]
    for ep in episodes[:top]:
        out.append("| %s | %d | %s | %s | %s | %.0f | %.0f | %d | %s | %s | %d | %s | `%s` |" % (
            ep["run"], ep["u"], ep["k"], ep.get("s", ""), ep["why"], float(ep["since"]), ep["for"], ep.get("w", 0),
            ep.get("at"), ep.get("to"), ep.get("d", 0), ep["how"], ep.get("by", "")))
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
        sys.exit("no trace for run %s" % run)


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
