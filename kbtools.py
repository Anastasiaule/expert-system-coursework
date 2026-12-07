"""
kbtools.py — сопровождение базы знаний:
  * проверка полноты и непротиворечивости БЗ;
  * конструктор правил (генерация кода CLIPS по описанию из интерфейса);
  * добавление мер в каталог и загрузка пользовательских модулей .clp
    с предварительной проверкой в изолированном окружении CLIPS.
"""
from __future__ import annotations

import itertools
import random
import re
import time
from datetime import datetime
from pathlib import Path

import engine
from engine import USER_DIR, KBLoadError, build_environment, consult, kb_files, scan_rule_sources

# Пары мер, которые не должны рекомендоваться одновременно
INCOMPATIBLE = [
    ("M-CLOSE", "M-MERGE", "перекрытие и сужение участка"),
    ("M-MANUAL", "M-SIGNAL-FLASH", "ручное регулирование и жёлтое мигание"),
]


# 
#  Проверка базы знаний
# 

def check_kb(kb, exhaustive: bool = True) -> dict:
    checks = []

    def add(title, ok, details="", level=None):
        checks.append({"title": title, "ok": ok, "level": level or ("ok" if ok else "error"),
                       "details": details})

    files = kb_files()
    sources = scan_rule_sources(files)
    rules_text = {n: v[-1][2] for n, v in sources.items()}

    # 1. Объём БЗ
    n = len(kb.rules)
    add(f"Объём базы знаний: {n} правил (требуется не менее 40)", n >= 40)

    # 2. Уникальность имён правил (CLIPS молча переопределяет правило с тем же именем)
    dups = {k: [f for f, _, _ in v] for k, v in sources.items() if len(v) > 1}
    add("Имена правил уникальны", not dups,
        "; ".join(f"{k}: {', '.join(v)}" for k, v in dups.items()))

    # 3. У каждого правила есть пояснение (используется в объяснении вывода)
    no_comment = [r.name for r in kb.rules.values() if not r.comment.strip()]
    add("У каждого правила есть текстовое пояснение", not no_comment, ", ".join(no_comment))

    # 4. Ссылки на меры: все меры из правил есть в каталоге
    catalog = set(kb.measures)
    used = set()
    for text in rules_text.values():
        used |= set(re.findall(r"\bM-[A-Z0-9-]+\b", text))
    used = {u.rstrip("-") for u in used}
    dangling = sorted(used - catalog)
    add("Все меры, упомянутые в правилах, описаны в каталоге", not dangling, ", ".join(dangling))

    # 5. Достижимость: каждая мера каталога рекомендуется хотя бы одним правилом
    recommended = set()
    for text in rules_text.values():
        recommended |= set(re.findall(r"\(recommend\s+\(measure\s+(M-[A-Z0-9-]+)\)\s+\(priority", text))
    unreachable = sorted(catalog - recommended)
    add("Каждая мера каталога выводится хотя бы одним правилом", not unreachable, ", ".join(unreachable),
        level=None if not unreachable else "warning")

    # 6. Полнота по типам событий: для каждого типа есть специальные правила
    event = next(p for p in kb.params if p["id"] == "event")
    uncovered = []
    for opt, label in zip(event["options"], event["labels"]):
        hits = [name for name, text in rules_text.items()
                if re.search(r"\(name event\)\s*\(value\s+[^)]*?(?<![~\w-])" + re.escape(opt) + r"(?![\w-])", text)
                and not re.search(r"~" + re.escape(opt) + r"(?![\w-])", text)]
        if not hits:
            uncovered.append(label)
    add("Для каждого типа события есть специальные правила", not uncovered, ", ".join(uncovered))

    # 7. Значения параметров в правилах допустимы
    bad_vals = []
    params = {p["id"]: p for p in kb.params}
    for name, text in rules_text.items():
        for pid, vals in re.findall(r"\(input \(name ([\w-]+)\) \(value ([^?)][^)]*)\)", text):
            p = params.get(pid)
            if not p:
                bad_vals.append(f"{name}: неизвестный параметр «{pid}»")
                continue
            if p["type"] == "number":
                continue
            allowed = set(p["options"]) if p["type"] == "choice" else {"yes", "no"}
            for v in re.split(r"[|&]", vals):
                v = v.strip().lstrip("~")
                if v and v not in allowed:
                    bad_vals.append(f"{name}: {pid} = {v}")
    add("Значения параметров в условиях правил допустимы", not bad_vals, "; ".join(bad_vals))

    # 8. Перебор ситуаций: отсутствие ошибок, пустых ответов и противоречий
    if exhaustive:
        stats = exhaustive_run(kb)
        add(f"Перебор {stats['runs']} ситуаций выполнен за {stats['seconds']:.1f} с без ошибок выполнения",
            not stats["errors"], "; ".join(stats["errors"][:5]))
        add("В каждой ситуации выдана хотя бы одна рекомендация", not stats["empty"],
            "; ".join(stats["empty"][:5]))
        add("Нет одновременных рекомендаций несовместимых мер", not stats["conflicts"],
            "; ".join(stats["conflicts"][:5]))
        add("Нет мер одновременно рекомендованных и исключённых", not stats["both"], "; ".join(stats["both"][:5]))
        add(f"Покрытие правил при переборе: {stats['coverage_pct']} % ({stats['fired_rules']} из {len(kb.rules)})",
            stats["coverage_pct"] >= 90, "Не сработали: " + ", ".join(stats["never_fired"]) if stats["never_fired"] else "",
            level="ok" if stats["coverage_pct"] >= 90 else "warning")
    else:
        stats = None

    return {"checks": checks, "stats": stats,
            "ok": all(c["level"] != "error" for c in checks)}


def exhaustive_run(kb) -> dict:
    """Перебор комбинаций ключевых параметров. Остальные — значения по умолчанию или варианты."""
    space = {
        "event": next(p for p in kb.params if p["id"] == "event")["options"],
        "location": ["segment", "signalized", "unsignalized"],
        "period": ["peak", "offpeak", "night"],
        "weather": ["clear", "rain", "snow", "ice"],
        "lanes-blocked": [0, 1, 2],
        "lanes-total": [1, 2, 3],
        "victims": ["no", "yes"],
    }
    # вспомогательные параметры выбираются детерминированно-случайно
    cyclic = {
        "detour": ["yes", "no"], "asudd": ["yes", "no"], "duration": ["short", "medium", "long"],
        "road-category": ["magistral", "local"], "intensity": [400, 1200, 2400, 3600],
    }
    keys = list(space)
    errors, empty, conflicts, both = [], [], [], []
    fired = set()
    runs = 0
    rng = random.Random(2026)  # детерминированный выбор вспомогательных параметров
    t0 = time.time()
    for i, combo in enumerate(itertools.product(*[space[k] for k in keys])):
        inp = dict(zip(keys, combo))
        if inp["lanes-blocked"] > inp["lanes-total"]:
            continue
        for k, vals in cyclic.items():
            inp[k] = rng.choice(vals)
        runs += 1
        try:
            res = consult(kb, inp)
        except Exception as exc:  # noqa: BLE001
            errors.append(f"{inp}: {exc}")
            continue
        fired |= {f["rule"] for f in res["firings"]}
        if any(m["level"] == "error" for m in res["messages"]):
            continue
        ids = {m["id"] for m in res["measures"]}
        tag = f"{inp['event']}/{inp['location']}/{inp['period']}/{inp['weather']}/{inp['lanes-blocked']}из{inp['lanes-total']}"
        if not ids:
            empty.append(tag)
        for a, b, what in INCOMPATIBLE:
            if a in ids and b in ids:
                conflicts.append(f"{tag}: {what}")
        if inp["detour"] == "no" and "M-DETOUR" in ids:
            conflicts.append(f"{tag}: объезд без альтернативного маршрута")
        if inp.get("victims") == "yes" and inp["event"] == "dtp" and "M-CLEAR" in ids:
            conflicts.append(f"{tag}: перемещение ТС при пострадавших")
        sup = {s["measure"] for s in res["suppressed"]}
        if ids & sup:
            both.append(f"{tag}: {', '.join(ids & sup)}")
    never = sorted(set(kb.rules) - fired)
    return {"runs": runs, "seconds": time.time() - t0, "errors": errors, "empty": empty,
            "conflicts": conflicts, "both": both, "fired_rules": len(fired & set(kb.rules)),
            "coverage_pct": round(100 * len(fired & set(kb.rules)) / max(1, len(kb.rules))),
            "never_fired": never}


# 
#  Конструктор правил
# 

def clips_string(s: str) -> str:
    return '"' + str(s).replace("\\", "\\\\").replace('"', '\\"') + '"'


def slugify(text: str) -> str:
    tr = dict(zip("абвгдеёжзийклмнопрстуфхцчшщъыьэюя",
                  ["a", "b", "v", "g", "d", "e", "e", "zh", "z", "i", "y", "k", "l", "m", "n", "o", "p", "r", "s",
                   "t", "u", "f", "h", "c", "ch", "sh", "sch", "", "y", "", "e", "yu", "ya"]))
    t = "".join(tr.get(c, c) for c in text.lower())
    t = re.sub(r"[^a-z0-9]+", "-", t).strip("-")
    return t[:30].strip("-") or "rule"


def next_user_rule_id(kb) -> str:
    nums = [int(m.group(1)) for n in kb.rules if (m := re.match(r"U(\d+)-", n))]
    return f"U{(max(nums) + 1) if nums else 1:02d}"


def condition_to_clips(cond: dict, idx: int, kb) -> str:
    """cond = {source: input|derived, name, op: in|not-in|gt|ge|lt|le|eq, values: [...]}"""
    source = cond.get("source", "input")
    if source not in ("input", "derived"):
        raise ValueError("Источник условия должен быть input или derived")
    name = cond["name"]
    if source == "input" and name not in {p["id"] for p in kb.params}:
        raise ValueError(f"Неизвестный параметр «{name}»")
    if source == "derived" and name not in kb.derived_info:
        raise ValueError(f"Неизвестный промежуточный вывод «{name}»")
    if not re.fullmatch(r"[a-z][a-z0-9-]*", name):
        raise ValueError("Недопустимое имя параметра")
    op = cond.get("op", "in")
    values = [str(v).strip() for v in cond.get("values", []) if str(v).strip()]
    if not values:
        raise ValueError(f"Для условия «{name}» не задано значение")
    if op in ("gt", "ge", "lt", "le", "eq"):
        try:
            num = float(values[0])
        except ValueError:
            raise ValueError(f"Для сравнения «{name}» нужно число") from None
        num_s = str(int(num)) if num.is_integer() else str(num)
        sym = {"gt": ">", "ge": ">=", "lt": "<", "le": "<=", "eq": "="}[op]
        var = f"?v{idx}"
        return f"   ({source} (name {name}) (value {var}&:(numberp {var})&:({sym} {var} {num_s})))"
    for v in values:
        if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9-]*", v):
            raise ValueError(f"Недопустимое значение «{v}»")
    if op == "in":
        return f"   ({source} (name {name}) (value {'|'.join(values)}))"
    if op == "not-in":
        return f"   ({source} (name {name}) (value {'&'.join('~' + v for v in values)}))"
    raise ValueError(f"Неизвестная операция {op}")


def generate_rule(kb, spec: dict) -> tuple[str, str]:
    """Сформировать текст правила CLIPS по спецификации из конструктора."""
    title = spec.get("title", "").strip()
    if not title:
        raise ValueError("Задайте пояснение правила — оно показывается в объяснении вывода")
    conds = spec.get("conditions") or []
    if not conds:
        raise ValueError("Добавьте хотя бы одно условие")
    rid = f"{next_user_rule_id(kb)}-{slugify(spec.get('slug') or title)}"
    lines = [f"(defrule {rid} {clips_string(title)}"]
    action = spec.get("action", "recommend")
    if action == "suppress":
        lines.append("   (declare (salience -50))")
    for i, c in enumerate(conds, 1):
        lines.append(condition_to_clips(c, i, kb))
    measure = spec.get("measure")
    if measure not in kb.measures:
        raise ValueError("Выберите меру из каталога")
    reason = spec.get("reason", "").strip() or title
    if action == "suppress":
        lines.append(f"   ?r <- (recommend (measure {measure}))")
        lines.append("   =>")
        lines.append("   (retract ?r)")
        lines.append(f"   (assert (suppressed (measure {measure}) (reason {clips_string(reason)}))))")
    else:
        prio = int(spec.get("priority", 2))
        if prio not in (1, 2, 3):
            raise ValueError("Приоритет — 1, 2 или 3")
        lines.append("   =>")
        lines.append(f"   (assert (recommend (measure {measure}) (priority {prio})")
        lines.append(f"      (reason {clips_string(reason)}))))")
    return rid, "\n".join(lines) + "\n"


def validate_code(code: str, kb) -> list[str]:
    """Проверить фрагмент БЗ в изолированном окружении: синтаксис и конфликты имён."""
    problems = []
    names = re.findall(r"\(defrule\s+([^\s()]+)", code)
    clash = [n for n in names if n in kb.rules]
    if clash:
        problems.append("Правила с такими именами уже есть: " + ", ".join(clash))
    tmp = USER_DIR / ".__check__.clp"
    tmp.write_text(code, encoding="utf-8")
    try:
        build_environment(extra_files=[tmp])
    except KBLoadError as exc:
        problems.append(exc.details or str(exc))
    finally:
        tmp.unlink(missing_ok=True)
    return problems


def user_file(name: str) -> Path:
    return USER_DIR / name


def append_user_code(code: str, filename: str = "50_user_rules.clp") -> Path:
    path = user_file(filename)
    header = "" if path.exists() else (
        ";;; Пользовательский модуль базы знаний (создан в конструкторе)\n")
    stamp = f";; добавлено {datetime.now():%d.%m.%Y %H:%M}\n"
    with path.open("a", encoding="utf-8") as fh:
        fh.write(header + "\n" + stamp + code)
    return path


def generate_measure(kb, spec: dict) -> tuple[str, str]:
    mid = spec.get("id", "").strip().upper()
    if not mid.startswith("M-"):
        mid = "M-" + mid
    if not re.fullmatch(r"M-[A-Z0-9-]+", mid):
        raise ValueError("Код меры: латинские буквы, цифры и дефис, например M-BUS-LANE")
    if mid in kb.measures:
        raise ValueError(f"Мера {mid} уже есть в каталоге")
    cat = spec.get("category", "traffic")
    if cat not in engine.CATEGORY_TITLES:
        raise ValueError("Неизвестная категория")
    title = spec.get("title", "").strip()
    if not title:
        raise ValueError("Укажите название меры")
    deff = slugify(mid) + "-" + datetime.now().strftime("%H%M%S")
    code = (f"(deffacts user-measure-{deff}\n"
            f"   (measure (id {mid}) (category {cat}) (title {clips_string(title)})\n"
            f"      (description {clips_string(spec.get('description', ''))})\n"
            f"      (norm {clips_string(spec.get('norm', ''))})))\n")
    return mid, code
