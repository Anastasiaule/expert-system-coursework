"""
app.py — веб-интерфейс экспертной системы (Flask).
Запуск:  python app.py [порт]   →   http://127.0.0.1:5050 (порт по умолчанию 5050)
"""
from __future__ import annotations

import json
import re
import threading
from pathlib import Path

from flask import Flask, jsonify, render_template, request

import engine
import kbtools

app = Flask(__name__)
app.json.ensure_ascii = False
LOCK = threading.Lock()          # окружение CLIPS не потокобезопасно
STATE = {"kb": engine.load_kb()}
SCENARIOS = Path(__file__).parent / "tests" / "scenarios.json"


def kb():
    return STATE["kb"]


def reload_kb():
    STATE["kb"] = engine.load_kb()


@app.get("/")
def index():
    return render_template("index.html")


@app.get("/api/catalog")
def api_catalog():
    k = kb()
    return jsonify({
        "params": k.params,
        "measures": list(k.measures.values()),
        "derived": list(k.derived_info.values()),
        "categories": engine.CATEGORY_TITLES,
        "stats": {"rules": len(k.rules), "measures": len(k.measures), "params": len(k.params),
                  "files": len(k.files)},
    })


@app.get("/api/scenarios")
def api_scenarios():
    return jsonify(json.loads(SCENARIOS.read_text(encoding="utf-8")))


@app.post("/api/consult")
def api_consult():
    with LOCK:
        return jsonify(engine.consult(kb(), request.get_json(force=True) or {}))


@app.get("/api/rules")
def api_rules():
    k = kb()
    rules = [vars(r) | {"user": r.module not in [f.name for f in engine.KB_DIR.glob("*.clp")]}
             for r in k.rules.values()]
    rules.sort(key=lambda r: (r["module"], r["name"]))
    user_files = [{"name": f.name, "size": f.stat().st_size,
                   "rules": len(re.findall(r"\(defrule", f.read_text(encoding="utf-8")))}
                  for f in sorted(engine.USER_DIR.glob("*.clp"))]
    return jsonify({"rules": rules, "files": k.files, "user_files": user_files})


@app.post("/api/rules/preview")
def api_rule_preview():
    spec = request.get_json(force=True)
    try:
        rid, code = kbtools.generate_rule(kb(), spec)
    except ValueError as exc:
        return jsonify({"ok": False, "errors": [str(exc)]})
    with LOCK:
        problems = kbtools.validate_code(code, kb())
    return jsonify({"ok": not problems, "errors": problems, "id": rid, "code": code})


@app.post("/api/rules/save")
def api_rule_save():
    spec = request.get_json(force=True)
    try:
        rid, code = kbtools.generate_rule(kb(), spec)
    except ValueError as exc:
        return jsonify({"ok": False, "errors": [str(exc)]})
    with LOCK:
        problems = kbtools.validate_code(code, kb())
        if problems:
            return jsonify({"ok": False, "errors": problems, "code": code})
        path = kbtools.append_user_code(code)
        reload_kb()
    return jsonify({"ok": True, "id": rid, "file": path.name, "code": code})


@app.post("/api/measures/save")
def api_measure_save():
    spec = request.get_json(force=True)
    try:
        mid, code = kbtools.generate_measure(kb(), spec)
    except ValueError as exc:
        return jsonify({"ok": False, "errors": [str(exc)]})
    with LOCK:
        problems = kbtools.validate_code(code, kb())
        if problems:
            return jsonify({"ok": False, "errors": problems})
        kbtools.append_user_code(code, "40_user_measures.clp")
        reload_kb()
    return jsonify({"ok": True, "id": mid, "code": code})


@app.post("/api/modules/upload")
def api_upload():
    f = request.files.get("file")
    if not f or not f.filename.lower().endswith(".clp"):
        return jsonify({"ok": False, "errors": ["Нужен файл с расширением .clp"]})
    name = re.sub(r"[^\w.-]", "_", Path(f.filename).name)
    code = f.read().decode("utf-8", errors="replace")
    with LOCK:
        if (engine.USER_DIR / name).exists():
            return jsonify({"ok": False, "errors": [f"Модуль {name} уже загружен — удалите его или переименуйте файл"]})
        problems = kbtools.validate_code(code, kb())
        if problems:
            return jsonify({"ok": False, "errors": problems})
        (engine.USER_DIR / name).write_text(code, encoding="utf-8")
        reload_kb()
    return jsonify({"ok": True, "file": name, "rules": len(kb().rules)})


@app.delete("/api/modules/<name>")
def api_delete_module(name):
    path = engine.USER_DIR / Path(name).name
    if path.suffix != ".clp" or not path.exists():
        return jsonify({"ok": False, "errors": ["Модуль не найден"]}), 404
    with LOCK:
        path.unlink()
        reload_kb()
    return jsonify({"ok": True})


@app.get("/api/modules/<name>")
def api_get_module(name):
    path = engine.USER_DIR / Path(name).name
    if path.suffix != ".clp" or not path.exists():
        return jsonify({"ok": False}), 404
    return jsonify({"ok": True, "code": path.read_text(encoding="utf-8")})


@app.get("/api/check")
def api_check():
    exhaustive = request.args.get("full", "1") == "1"
    with LOCK:
        report = kbtools.check_kb(kb(), exhaustive=exhaustive)
    import tests.run_tests as rt  # noqa: PLC0415
    with LOCK:
        report["scenarios"] = rt.run(verbose=False)
    return jsonify(report)


@app.post("/api/reload")
def api_reload():
    with LOCK:
        reload_kb()
    return jsonify({"ok": True, "rules": len(kb().rules)})


if __name__ == "__main__":
    import os
    import sys
    port = int(sys.argv[1]) if len(sys.argv) > 1 else int(os.environ.get("PORT", 5050))
    print(f"ОДД-Эксперт: http://127.0.0.1:{port}")
    app.run(debug=False, threaded=True, port=port)
