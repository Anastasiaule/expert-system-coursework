"""Прогон тестовых сценариев: python tests/run_tests.py"""
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import engine  # noqa: E402


def run(verbose=True):
    kb = engine.load_kb()
    scenarios = json.loads((Path(__file__).parent / "scenarios.json").read_text(encoding="utf-8"))
    results = []
    for sc in scenarios:
        res = engine.consult(kb, sc["inputs"])
        got = {m["id"] for m in res["measures"]}
        sup = {s["measure"] for s in res["suppressed"]}
        problems = [f"нет {m}" for m in sc.get("expect", []) if m not in got]
        problems += [f"лишняя {m}" for m in sc.get("forbid", []) if m in got]
        problems += [f"не исключена {m}" for m in sc.get("suppressed", []) if m not in sup]
        has_err = any(m["level"] == "error" for m in res["messages"])
        if sc.get("error") and not has_err:
            problems.append("ожидалось сообщение об ошибке")
        results.append({"id": sc["id"], "name": sc["name"], "ok": not problems, "problems": problems,
                        "measures": len(got), "fired": res["stats"]["fired"],
                        "impact": res["derived"].get("impact", {}).get("text", "—"),
                        "z": res["derived"].get("z", {}).get("text", "—")})
        if verbose:
            mark = "PASS" if not problems else "FAIL"
            print(f"{mark} {sc['id']} {sc['name']:<32} мер: {len(got):>2}  правил: {res['stats']['fired']:>2}"
                  f"  z={results[-1]['z']:<6} {'; '.join(problems)}")
    if verbose:
        print(f"\nИтого: {sum(r['ok'] for r in results)} из {len(results)} сценариев пройдено")
    return results


if __name__ == "__main__":
    r = run()
    sys.exit(0 if all(x["ok"] for x in r) else 1)
