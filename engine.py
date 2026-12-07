"""
engine.py — обвязка над CLIPS (clipspy) для экспертной системы
«Выбор мер управления дорожным движением при возникновении дорожных событий».

Функции модуля:
  * загрузка базы знаний из всех файлов kb/*.clp и kb/user/*.clp (в порядке имён);
  * чтение каталогов (параметры, меры, описания выводов) прямо из БЗ;
  * запуск прямого логического вывода для заданной ситуации;
  * разбор трассы CLIPS (watch rules/facts) и построение цепочки объяснения:
    какое правило, на каких фактах сработало и что вывело.
"""
from __future__ import annotations

import re
from dataclasses import dataclass, field
from pathlib import Path

import clips

BASE_DIR = Path(__file__).resolve().parent
KB_DIR = BASE_DIR / "kb"
USER_DIR = KB_DIR / "user"

PRIORITY_TITLES = {1: "Немедленно", 2: "Первоочередно", 3: "Дополнительно"}
CATEGORY_TITLES = {
    "safety": "Безопасность", "traffic": "Организация движения", "signal": "Светофорное регулирование",
    "info": "Информирование", "services": "Службы",
}

RE_FIRE = re.compile(r"^FIRE\s+(\d+)\s+(\S+):\s*(.*)$")
RE_ASSERT = re.compile(r"^==>\s+f-(\d+)\s+(.*)$")
RE_RETRACT = re.compile(r"^<==\s+f-(\d+)\s+(.*)$")
RE_DEFRULE = re.compile(r"\(defrule\s+([^\s()]+)\s*(?:\"((?:[^\"\\]|\\.)*)\")?", re.S)
RE_SLOT = re.compile(r"\((\w[\w-]*)\s+(\"(?:[^\"\\]|\\.)*\"|[^()]*?)\)")


def kb_files() -> list[Path]:
    """Файлы базы знаний в порядке загрузки: сначала основная БЗ, затем пользовательские модули."""
    return sorted(KB_DIR.glob("*.clp")) + sorted(USER_DIR.glob("*.clp"))


def py(value):
    """Преобразование значения CLIPS в тип Python."""
    if isinstance(value, (clips.Symbol, clips.InstanceName)):
        return str(value)
    if isinstance(value, (tuple, list)):
        return [py(v) for v in value]
    return value


def parse_fact_text(text: str) -> tuple[str, dict]:
    """Разбор строки факта из трассы: '(derived (name z) (value 1.2) (text \"...\"))'."""
    text = text.strip()
    m = re.match(r"^\((\S+)\s*(.*)\)$", text, re.S)
    if not m:
        return "", {}
    tmpl, body = m.group(1), m.group(2)
    slots = {}
    for name, val in RE_SLOT.findall(body):
        val = val.strip()
        if val.startswith('"'):
            val = val[1:-1].replace('\\"', '"')
        slots[name] = val
    return tmpl, slots


class TraceRouter(clips.Router):
    """Маршрутизатор вывода CLIPS: собирает трассу и сообщения об ошибках."""

    def __init__(self):
        super().__init__("es-trace", 40)
        self.chunks: list[str] = []

    def query(self, name):
        return name in ("wtrace", "stdout", "werror", "wwarning", "wdialog")

    def write(self, name, message):
        self.chunks.append(message)

    def text(self) -> str:
        return "".join(self.chunks)

    def clear(self):
        self.chunks.clear()


@dataclass
class RuleInfo:
    name: str
    comment: str
    module: str
    salience: int
    text: str


@dataclass
class KnowledgeBase:
    """Загруженная база знаний и метаданные о ней."""
    env: clips.Environment
    router: TraceRouter
    rules: dict[str, RuleInfo] = field(default_factory=dict)
    params: list[dict] = field(default_factory=list)
    measures: dict[str, dict] = field(default_factory=dict)
    derived_info: dict[str, dict] = field(default_factory=dict)
    files: list[str] = field(default_factory=list)


def build_environment(extra_files: list[Path] | None = None, extra_code: str | None = None):
    """Создать окружение CLIPS и загрузить в него БЗ (+ дополнительные файлы для проверки)."""
    env = clips.Environment()
    router = TraceRouter()
    env.add_router(router)
    files = kb_files() + list(extra_files or [])
    for f in files:
        router.clear()
        try:
            env.load(str(f))
        except clips.CLIPSError as exc:
            raise KBLoadError(f.name, router.text() or str(exc)) from exc
    if extra_code:
        router.clear()
        try:
            env.build(extra_code)
        except clips.CLIPSError as exc:
            raise KBLoadError("новое правило", router.text() or str(exc)) from exc
    return env, router, files


class KBLoadError(Exception):
    def __init__(self, source, details):
        super().__init__(f"{source}: {details}")
        self.source = source
        self.details = details.strip()


def scan_rule_sources(files: list[Path]) -> dict[str, tuple[str, str, str]]:
    """Имя правила -> (файл, комментарий, исходный текст). Нужен для объяснений и проверки БЗ."""
    found = {}
    for f in files:
        src = f.read_text(encoding="utf-8")
        starts = [m for m in RE_DEFRULE.finditer(src)]
        for i, m in enumerate(starts):
            end = starts[i + 1].start() if i + 1 < len(starts) else len(src)
            body = src[m.start():end]
            # обрезаем хвостовые комментарии до следующего правила
            body = re.sub(r"\n(;[^\n]*\n?|\s*\n)*$", "\n", body).rstrip()
            found.setdefault(m.group(1), []).append((f.name, m.group(2) or "", body))
    return found


def load_kb() -> KnowledgeBase:
    env, router, files = build_environment()
    kb = KnowledgeBase(env=env, router=router, files=[f.name for f in files])
    sources = scan_rule_sources(files)
    for rule in env.rules():
        name = rule.name
        module, comment, text = sources.get(name, [("?", "", str(rule))])[-1]
        sal = 0
        m = re.search(r"\(salience\s+(-?\d+)\)", text)
        if m:
            sal = int(m.group(1))
        kb.rules[name] = RuleInfo(name, comment, module, sal, text)
    env.reset()
    for fact in env.facts():
        t = fact.template.name
        data = {k: py(v) for k, v in dict(fact).items()}
        if t == "param":
            kb.params.append(data)
        elif t == "measure":
            kb.measures[data["id"]] = data
        elif t == "derived-info":
            kb.derived_info[data["name"]] = data
    kb.params.sort(key=lambda p: p["order"])
    return kb


# ---------------------------------------------------------------------------
#  Логический вывод
# ---------------------------------------------------------------------------

def normalize_inputs(kb: KnowledgeBase, raw: dict) -> dict:
    """Привести ввод к типам БЗ; для скрытых зависимых параметров подставить значение по умолчанию."""
    values = {}
    for p in kb.params:
        pid = p["id"]
        v = raw.get(pid, p["default"])
        if p["type"] == "number":
            try:
                v = int(float(v))
            except (TypeError, ValueError):
                v = int(p["default"])
        elif p["type"] == "bool":
            v = "yes" if str(v).lower() in ("yes", "true", "1", "on", "да") else "no"
        else:
            v = str(v)
            if p["options"] and v not in p["options"]:
                v = str(p["default"])
        values[pid] = v
    for p in kb.params:  # скрытые параметры получают значения по умолчанию
        dep = p.get("depends_on") or p.get("depends-on")
        dep_vals = p.get("depends-values") or []
        if dep and dep != "none" and values.get(dep) not in dep_vals:
            values[p["id"]] = p["default"] if p["type"] != "bool" else str(p["default"])
    return values


def consult(kb: KnowledgeBase, raw_inputs: dict) -> dict:
    env, router = kb.env, kb.router
    inputs = normalize_inputs(kb, raw_inputs)
    env.reset()
    tmpl = env.find_template("input")
    router.clear()
    env.eval("(watch facts)")
    env.eval("(watch rules)")
    for name, value in inputs.items():
        tmpl.assert_fact(name=clips.Symbol(name),
                         value=value if isinstance(value, (int, float)) else clips.Symbol(value))
    env.run()
    env.eval("(unwatch all)")
    trace = router.text()

    # --- разбор трассы ---
    facts: dict[int, dict] = {}      # индекс факта -> описание
    firings: list[dict] = []
    current = None
    for line in trace.splitlines():
        line = line.strip()
        if m := RE_FIRE.match(line):
            premises = [int(x) for x in re.findall(r"f-(\d+)", m.group(3))]
            current = {"n": int(m.group(1)), "rule": m.group(2), "premises": premises,
                       "asserted": [], "retracted": []}
            firings.append(current)
        elif m := RE_ASSERT.match(line):
            idx = int(m.group(1))
            tmpl_name, slots = parse_fact_text(m.group(2))
            facts[idx] = {"id": idx, "template": tmpl_name, "slots": slots,
                          "by": current["n"] if current else None, "retracted_by": None}
            if current:
                current["asserted"].append(idx)
        elif m := RE_RETRACT.match(line):
            idx = int(m.group(1))
            if idx in facts and current:
                facts[idx]["retracted_by"] = current["n"]
                current["retracted"].append(idx)

    param_by_id = {p["id"]: p for p in kb.params}
    for f in facts.values():
        f["label"] = describe_fact(kb, f, param_by_id)

    fire_by_n = {fr["n"]: fr for fr in firings}
    for fr in firings:
        info = kb.rules.get(fr["rule"])
        fr["comment"] = info.comment if info else ""
        fr["module"] = info.module if info else ""
        fr["premise_labels"] = [facts[i]["label"] for i in fr["premises"] if i in facts]
        fr["conclusion_labels"] = [facts[i]["label"] for i in fr["asserted"] if i in facts]
        fr["retract_labels"] = [facts[i]["label"] for i in fr["retracted"] if i in facts]

    # --- итоговые факты ---
    derived, recs, suppressed, messages = {}, [], [], []
    for f in facts.values():
        s, t = f["slots"], f["template"]
        if t == "derived" and f["retracted_by"] is None:
            derived[s.get("name")] = {"value": s.get("value"), "text": s.get("text", ""), "fact": f["id"]}
        elif t == "recommend":
            recs.append(f)
        elif t == "suppressed":
            suppressed.append({"measure": s.get("measure"), "reason": s.get("reason"),
                               "title": kb.measures.get(s.get("measure"), {}).get("title", s.get("measure")),
                               "rule": fire_by_n[f["by"]]["rule"] if f["by"] else ""})
        elif t == "message":
            messages.append({"level": s.get("level"), "text": s.get("text")})

    measures = merge_recommendations(kb, recs, facts, fire_by_n)
    # убрать из исключённых те меры, которые всё же рекомендованы другим правилом
    active_ids = {m["id"] for m in measures}
    suppressed = [s for s in suppressed if s["measure"] not in active_ids]

    summary = []
    for name, info in kb.derived_info.items():
        if info.get("show") == "yes" and name in derived:
            summary.append({"name": name, "label": info["label"], "text": derived[name]["text"],
                            "value": derived[name]["value"]})

    return {
        "inputs": inputs,
        "derived": derived,
        "summary": summary,
        "measures": measures,
        "suppressed": suppressed,
        "messages": messages,
        "firings": firings,
        "stats": {"fired": len(firings), "rules_total": len(kb.rules),
                  "facts": len(facts), "measures": len(measures)},
    }


def describe_fact(kb: KnowledgeBase, f: dict, param_by_id: dict) -> str:
    s, t = f["slots"], f["template"]
    if t == "input":
        p = param_by_id.get(s.get("name"))
        if not p:
            return f"{s.get('name')} = {s.get('value')}"
        v = s.get("value")
        if p["type"] == "choice" and v in p["options"]:
            v = p["labels"][p["options"].index(v)]
        elif p["type"] == "bool":
            v = "да" if v == "yes" else "нет"
        return f"{p['label']}: {v}"
    if t == "derived":
        info = kb.derived_info.get(s.get("name"), {})
        return f"{info.get('label', s.get('name'))}: {s.get('text') or s.get('value')}"
    if t == "recommend":
        m = kb.measures.get(s.get("measure"), {})
        return f"Рекомендация: {m.get('title', s.get('measure'))}"
    if t == "suppressed":
        m = kb.measures.get(s.get("measure"), {})
        return f"Исключено: {m.get('title', s.get('measure'))}"
    if t == "message":
        return f"Сообщение: {s.get('text')}"
    return f"{t} {s}"


def explanation_tree(fact_id: int, facts: dict, fire_by_n: dict, kb, depth=0, seen=None) -> dict:
    """Дерево «почему»: факт <- правило <- факты-посылки <- ... <- исходные данные."""
    seen = set() if seen is None else seen
    f = facts[fact_id]
    node = {"label": f["label"], "kind": f["template"], "children": [], "rule": None}
    if f["by"] is None or depth > 12 or fact_id in seen:
        return node
    seen = seen | {fact_id}
    fr = fire_by_n[f["by"]]
    info = kb.rules.get(fr["rule"])
    node["rule"] = {"name": fr["rule"], "comment": info.comment if info else ""}
    for p in fr["premises"]:
        if p in facts:
            node["children"].append(explanation_tree(p, facts, fire_by_n, kb, depth + 1, seen))
    return node


def merge_recommendations(kb, recs, facts, fire_by_n) -> list[dict]:
    """Объединить рекомендации одной меры от разных правил: берётся высший приоритет."""
    by_measure: dict[str, dict] = {}
    for f in recs:
        if f["retracted_by"] is not None:
            continue
        s = f["slots"]
        mid = s.get("measure")
        cat = kb.measures.get(mid, {})
        prio = int(s.get("priority", 2))
        rule = fire_by_n[f["by"]]["rule"] if f["by"] else ""
        entry = by_measure.setdefault(mid, {
            "id": mid, "title": cat.get("title", mid), "category": cat.get("category", "info"),
            "category_title": CATEGORY_TITLES.get(cat.get("category"), ""),
            "description": cat.get("description", ""), "norm": cat.get("norm", ""),
            "priority": prio, "reasons": [], "trees": []})
        entry["priority"] = min(entry["priority"], prio)
        entry["reasons"].append({"rule": rule, "text": s.get("reason", ""),
                                 "comment": kb.rules[rule].comment if rule in kb.rules else ""})
        entry["trees"].append(explanation_tree(f["id"], facts, fire_by_n, kb))
    items = list(by_measure.values())
    order = list(CATEGORY_TITLES)
    items.sort(key=lambda e: (e["priority"], order.index(e["category"]) if e["category"] in order else 9, e["title"]))
    for e in items:
        e["priority_title"] = PRIORITY_TITLES[e["priority"]]
    return items


if __name__ == "__main__":
    kb = load_kb()
    print("Правил:", len(kb.rules), "| параметров:", len(kb.params), "| мер:", len(kb.measures))
    res = consult(kb, {})
    for m in res["measures"]:
        print(f"[{m['priority']}] {m['title']}  <- {', '.join(r['rule'] for r in m['reasons'])}")
    for s in res["suppressed"]:
        print("  исключено:", s["title"], "—", s["reason"])
    for s in res["summary"]:
        print("  ", s["label"], "=", s["text"])
