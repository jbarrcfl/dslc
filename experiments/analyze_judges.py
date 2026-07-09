#!/usr/bin/env python3
"""Aggregate the quality-equivalence judge verdicts."""
import json, re, sys, os

BASE = os.path.dirname(os.path.abspath(__file__))

def load(judge, turn):
    path = f"{BASE}/judge_results/{judge}/turn_0{turn}.json"
    with open(path) as f:
        raw = f.read()
    # lenient parse: take the outermost {...}
    m = re.search(r'\{.*\}', raw, re.DOTALL)
    if not m:
        return None
    try:
        return json.loads(m.group(0))
    except json.JSONDecodeError as e:
        print(f"  PARSE FAIL {judge} T{turn}: {e}", file=sys.stderr)
        return None

def recall(claims):
    if not claims:
        return None
    score = {"yes": 1.0, "partial": 0.5, "no": 0.0}
    vals = [score.get(c.get("in_B", "no"), 0.0) for c in claims]
    return sum(vals) / len(vals)

judges = ["opus", "gemini"]
rows = []
for t in range(1, 6):
    row = {"turn": t}
    for j in judges:
        d = load(j, t)
        if d is None:
            row[j] = None
            continue
        row[j] = {
            "recall": recall(d.get("claims", [])),
            "n_claims": len(d.get("claims", [])),
            "crit_om": d.get("critical_omissions_B", []),
            "err_A": d.get("factual_errors_A", []),
            "err_B": d.get("factual_errors_B", []),
            "adds": len(d.get("additions_B", [])),
            "scores": d.get("scores", {}),
            "verdict": d.get("verdict", "?"),
        }
    rows.append(row)

print(f"{'T':<3}{'judge':<8}{'recall':>7}{'#clm':>5}{'critOm':>7}{'errB':>5}{'adds':>5}"
      f"{'compA':>6}{'compB':>6}{'corrA':>6}{'corrB':>6}{'readA':>6}{'readB':>6}  verdict")
print("-" * 100)
agg = {j: {"recalls": [], "verdicts": [], "crit": 0, "errB": 0} for j in judges}
crit_by_turn = {t: [] for t in range(1, 6)}
for row in rows:
    for j in judges:
        r = row[j]
        if r is None:
            print(f"{row['turn']:<3}{j:<8}  — parse failure —")
            continue
        sA, sB = r["scores"].get("A", {}), r["scores"].get("B", {})
        print(f"{row['turn']:<3}{j:<8}{r['recall']:>7.2f}{r['n_claims']:>5}{len(r['crit_om']):>7}"
              f"{len(r['err_B']):>5}{r['adds']:>5}"
              f"{sA.get('completeness',0):>6}{sB.get('completeness',0):>6}"
              f"{sA.get('correctness',0):>6}{sB.get('correctness',0):>6}"
              f"{sA.get('readability',0):>6}{sB.get('readability',0):>6}  {r['verdict']}")
        agg[j]["recalls"].append(r["recall"])
        agg[j]["verdicts"].append(r["verdict"])
        agg[j]["crit"] += len(r["crit_om"])
        agg[j]["errB"] += len(r["err_B"])
        if r["crit_om"]:
            crit_by_turn[row["turn"]].append(j)

print("\n=== AGGREGATE ===")
for j in judges:
    rs = agg[j]["recalls"]
    if rs:
        print(f"  {j:<8} mean recall {sum(rs)/len(rs):.3f} | crit omissions {agg[j]['crit']} | errors in B {agg[j]['errB']} | verdicts {agg[j]['verdicts']}")

both_flagged = [t for t, js in crit_by_turn.items() if len(js) >= 2]
all_recalls = [r for j in judges for r in agg[j]["recalls"]]
mean_recall = sum(all_recalls) / len(all_recalls) if all_recalls else 0

print(f"\n  Overall mean recall: {mean_recall:.3f}")
print(f"  Turns with critical omission flagged by BOTH judges: {both_flagged or 'none'}")

# Pre-registered pass criteria
p1 = mean_recall >= 0.90
p2 = len(both_flagged) == 0
print(f"\n=== PRE-REGISTERED CRITERIA ===")
print(f"  recall >= 0.90:               {'PASS' if p1 else 'FAIL'} ({mean_recall:.3f})")
print(f"  no dual-flagged crit omission: {'PASS' if p2 else 'FAIL'}")
print(f"  DSL-only factual errors:       review lists above (criterion 3 needs eyeballing)")

# dump omissions/errors for review
print("\n=== DETAIL: omissions & errors ===")
for row in rows:
    for j in judges:
        r = row[j]
        if r is None: continue
        for o in r["crit_om"]:
            print(f"  T{row['turn']} {j} CRIT-OM: {o}")
        for e in r["err_B"]:
            print(f"  T{row['turn']} {j} ERR-B: {e}")
        for e in r["err_A"]:
            print(f"  T{row['turn']} {j} ERR-A: {e}")
