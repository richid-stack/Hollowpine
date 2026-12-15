"""Fails (exit 1) when worn gear sinks into the body more than the limits allow. Reads the file gear_probe.py wrote.

  python3 gear_check.py <probe.json>

The numbers are the share of the gear's points that lie more than 2 mm inside the body: at rest, on average over every frame of
every recorded clip, and in the worst single frame. Before the gear was shaped to the body and skinned to it, the vest sat at
23% at rest and 24% on average (worst frame 46%); the limits below keep it from ever creeping back there.
"""
import json
import sys

LIMITS = {  # piece: (at rest, average over the clips, worst frame)
    "vest": (0.5, 3.0, 20.0),
    "plates": (0.5, 3.0, 20.0),
    "helmet": (0.5, 1.0, 3.0),
}

data = json.load(open(sys.argv[1]))["summary"]
failed = False
for name, (rest_limit, mean_limit, worst_limit) in LIMITS.items():
    if name not in data:
        continue
    s = data[name]
    rest, mean, worst = s["rest"]["inside_2mm_pct"], s["mean_inside_2mm_pct"], s["worst_pct"][2]
    ok = rest <= rest_limit and mean <= mean_limit and worst <= worst_limit
    failed |= not ok
    print("GEARCHECK %-6s %s: at rest %.2f%% (limit %.1f), average %.2f%% (limit %.1f), worst frame %.1f%% in %s #%d (limit %.0f)"
          % (name, "ok" if ok else "TOO MUCH IN THE BODY", rest, rest_limit, mean, mean_limit, worst, s["worst_pct"][0], s["worst_pct"][1], worst_limit))
sys.exit(1 if failed else 0)
