/* ОДД-Эксперт — клиентская часть */
const $ = (s, el = document) => el.querySelector(s);
const $$ = (s, el = document) => [...el.querySelectorAll(s)];
const esc = (s) => String(s ?? "").replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));
const api = async (url, opts = {}) => {
  const r = await fetch(url, opts.body && !(opts.body instanceof FormData)
    ? { ...opts, headers: { "Content-Type": "application/json" }, body: JSON.stringify(opts.body) } : opts);
  return r.json();
};
const toast = (text) => {
  const t = $("#toast"); t.textContent = text; t.classList.add("show");
  clearTimeout(t._h); t._h = setTimeout(() => t.classList.remove("show"), 2600);
};

let CATALOG = null;
let SCENARIOS = [];
const values = {};

/*вкладки*/
$$("#tabs button").forEach((b) => b.addEventListener("click", () => {
  $$("#tabs button").forEach((x) => x.classList.toggle("active", x === b));
  $$(".tab-panel").forEach((p) => p.classList.toggle("active", p.id === "tab-" + b.dataset.tab));
  if (b.dataset.tab === "kb") loadRules();
}));

/*каталог и форма*/
async function loadCatalog() {
  CATALOG = await api("/api/catalog");
  const s = CATALOG.stats;
  $("#kbStats").innerHTML = `<b>${s.rules}</b> правил · <b>${s.measures}</b> мер<br><b>${s.params}</b> параметров · <b>${s.files}</b> модулей`;
  if (!Object.keys(values).length) CATALOG.params.forEach((p) => (values[p.id] = p.default));
  buildForm();
  buildBuilder();
}

function buildForm() {
  const form = $("#situationForm");
  form.innerHTML = "";
  const groups = {};
  CATALOG.params.forEach((p) => (groups[p.group] ??= []).push(p));
  for (const [g, ps] of Object.entries(groups)) {
    const box = document.createElement("div");
    box.className = "fgroup";
    box.innerHTML = `<div class="fgroup-title">${esc(g)}</div>`;
    ps.forEach((p) => box.appendChild(paramControl(p)));
    form.appendChild(box);
  }
  updateVisibility();
}

function paramControl(p) {
  const row = document.createElement("div");
  row.className = "fparam";
  row.dataset.param = p.id;
  const hint = p.hint ? `<div class="hint">${esc(p.hint)}</div>` : "";
  if (p.type === "choice" && p.options.length > 3) {
    row.classList.add("wide");
    row.innerHTML = `<label>${esc(p.label)}</label>${hint}<select>${p.options
      .map((o, i) => `<option value="${o}">${esc(p.labels[i])}</option>`).join("")}</select>`;
    const sel = $("select", row);
    sel.value = values[p.id];
    sel.addEventListener("change", () => set(p.id, sel.value));
  } else if (p.type === "choice") {
    row.classList.add("wide");
    row.innerHTML = `<label>${esc(p.label)}</label>${hint}<div class="seg">${p.options
      .map((o, i) => `<button type="button" data-v="${o}">${esc(p.labels[i])}</button>`).join("")}</div>`;
    $$(".seg button", row).forEach((b) => b.addEventListener("click", () => set(p.id, b.dataset.v)));
  } else if (p.type === "bool") {
    row.innerHTML = `<div><label>${esc(p.label)}</label>${hint}</div>
      <label class="switch"><input type="checkbox"><span></span></label>`;
    const cb = $("input", row);
    cb.addEventListener("change", () => set(p.id, cb.checked ? "yes" : "no"));
  } else {
    row.innerHTML = `<div><label>${esc(p.label)}</label>${hint}</div>
      <div class="num"><button type="button" data-d="-1">−</button><input type="number" min="${p.min}" max="${p.max}">
      <button type="button" data-d="1">+</button></div>`;
    const inp = $("input", row);
    const step = p.max > 100 ? 100 : 1;
    inp.addEventListener("change", () => set(p.id, clamp(+inp.value, p)));
    $$("button", row).forEach((b) => b.addEventListener("click", () => set(p.id, clamp(+values[p.id] + step * +b.dataset.d, p))));
  }
  syncControl(row, p);
  return row;
}
const clamp = (v, p) => Math.max(p.min, Math.min(p.max, isNaN(v) ? p.default : v));

function syncControl(row, p) {
  const v = values[p.id];
  if (p.type === "choice" && p.options.length > 3) $("select", row).value = v;
  else if (p.type === "choice") $$(".seg button", row).forEach((b) => b.classList.toggle("on", b.dataset.v === v));
  else if (p.type === "bool") $("input", row).checked = v === "yes";
  else $("input", row).value = v;
}

function set(id, v) {
  values[id] = v;
  const p = CATALOG.params.find((x) => x.id === id);
  syncControl($(`.fparam[data-param="${id}"]`), p);
  $$("#presets .chip").forEach((c) => c.classList.remove("active"));
  updateVisibility();
}

function updateVisibility() {
  CATALOG.params.forEach((p) => {
    const dep = p["depends-on"];
    const row = $(`.fparam[data-param="${p.id}"]`);
    if (row) row.classList.toggle("hidden", dep && dep !== "none" && !p["depends-values"].includes(values[dep]));
  });
}

async function loadScenarios() {
  SCENARIOS = await api("/api/scenarios");
  $("#presets").innerHTML = SCENARIOS.map((s) =>
    `<button class="chip" type="button" data-id="${s.id}" title="${esc(s.description)}">${esc(s.name)}</button>`).join("");
  $$("#presets .chip").forEach((c) => c.addEventListener("click", () => {
    const sc = SCENARIOS.find((s) => s.id === c.dataset.id);
    CATALOG.params.forEach((p) => (values[p.id] = sc.inputs[p.id] ?? p.default));
    CATALOG.params.forEach((p) => syncControl($(`.fparam[data-param="${p.id}"]`), p));
    updateVisibility();
    $$("#presets .chip").forEach((x) => x.classList.toggle("active", x === c));
    runConsult();
  }));
}

/*консультация*/
$("#runBtn").addEventListener("click", (e) => { e.preventDefault(); runConsult(); });

async function runConsult() {
  $("#result").innerHTML = `<div class="card"><span class="spinner"></span>Выполняется логический вывод…</div>`;
  const res = await api("/api/consult", { method: "POST", body: values });
  renderResult(res);
}

const IMPACT_TEXT = {
  low: "Поток справляется — достаточно мер безопасности",
  medium: "Поток близок к насыщению",
  high: "Образуется затор — требуется перераспределение потока",
  critical: "Критическая ситуация — затор в час пик, нужен полный комплекс мер",
};

function renderResult(res) {
  const d = res.derived;
  const err = res.messages.some((m) => m.level === "error");
  const impact = d.impact?.value;
  let html = "";
  html += err
    ? `<div class="banner error"><div><div class="lvl">Вывод остановлен</div><div class="big">Ошибка исходных данных</div></div></div>`
    : `<div class="banner ${impact}"><div><div class="lvl">Влияние на поток</div><div class="big">${esc(d.impact?.text || "—")}</div></div>
       <div class="desc">${esc(IMPACT_TEXT[impact] || "")}<br>Риск вторичных ДТП: <b>${esc(d.risk?.text || "—")}</b></div></div>`;
  html += res.messages.map((m) => `<div class="msg ${m.level}">${esc(m.text)}</div>`).join("");

  if (!err && d.z) {
    const pos = (z) => (z === "inf" ? 100 : Math.min(100, (+z / 1.5) * 100));
    html += `<div class="kpis">
      <div class="kpi gauge"><div class="k">Загрузка участка z = N / P</div>
        <div class="v">${esc(d["z-base"]?.text)} → ${esc(d.z.text)}</div>
        <div class="gauge-bar"><i class="base" style="left:${pos(d["z-base"]?.value)}%" title="без события"></i><i style="left:${pos(d.z.value)}%" title="при событии"></i></div>
        <div class="gauge-scale"><span style="left:0">0</span><span style="left:53.3%">0,8</span><span style="left:66.6%">1,0</span><span style="left:100%">1,5+</span></div></div>
      ${kpi("Состояние потока", d.saturation?.text)}
      ${kpi("Очередь", d["queue-km"]?.text || "не образуется")}
    </div>`;
  }

  if (res.measures.length) {
    html += `<div class="section-h">Рекомендуемые меры <span class="muted small">(${res.measures.length})</span></div>`;
    for (const pr of [1, 2, 3]) {
      const ms = res.measures.filter((m) => m.priority === pr);
      if (!ms.length) continue;
      html += `<div class="prio-block prio-${pr}"><div class="prio-head"><div class="prio-num">${pr}</div><b>${ms[0].priority_title}</b>
        <span class="muted small">${pr === 1 ? "безопасность и службы" : "управление потоком"}</span></div>
        <div class="measures">${ms.map(measureCard).join("")}</div></div>`;
    }
  }
  if (res.suppressed.length) {
    html += `<div class="suppressed"><span class="label-sm">Исключено</span> ${res.suppressed
      .map((s) => `<s>${esc(s.title)}</s> — ${esc(s.reason)} <span class="rule-badge">${esc(s.rule)}</span>`).join("; ")}</div>`;
  }
  html += chainTable(res);
  $("#result").innerHTML = html;
  $$(".why-btn").forEach((b) => b.addEventListener("click", () => {
    const w = b.closest(".measure").querySelector(".why");
    w.classList.toggle("open");
    b.textContent = w.classList.contains("open") ? "Скрыть" : "Почему?";
  }));
  $$(".stage-chip").forEach((c) => c.addEventListener("click", () => {
    $$(".stage-chip").forEach((x) => x.classList.toggle("active", x === c));
    $$("table.fire tbody tr").forEach((tr) => (tr.style.display = !c.dataset.s || tr.dataset.s === c.dataset.s ? "" : "none"));
  }));
}

const kpi = (k, v, raw) => `<div class="kpi"><div class="k">${k}</div><div class="v">${raw ? v : esc(v ?? "—")}</div></div>`;

function measureCard(m) {
  const reasons = m.reasons.map((r) => `<div class="reason"><span class="rule-badge" title="${esc(r.comment)}">${esc(r.rule)}</span> ${esc(r.text)}</div>`).join("");
  const trees = m.trees.map((t) => `<ul class="tree">${treeNode(t)}</ul>`).join("");
  return `<div class="measure cat-${m.category}">
    <div class="mt">${esc(m.title)}</div>
    <div class="meta"><span class="tag">${esc(m.category_title)}</span>
      <button class="why-btn" type="button">Почему?</button></div>
    <div class="why">${m.description ? `<div class="md">${esc(m.description)}${m.norm ? ` <span class="norm">(${esc(m.norm)})</span>` : ""}</div>` : ""}
      ${reasons}<div class="label-sm" style="margin-top:8px">Цепочка вывода</div>${trees}</div>
  </div>`;
}

function treeNode(n) {
  const rule = n.rule ? ` <span class="node-rule">← ${esc(n.rule.name)}: ${esc(n.rule.comment)}</span>` : n.kind === "input" ? ` <span class="node-rule">(исходные данные)</span>` : "";
  const kids = n.children?.length ? `<ul>${n.children.map(treeNode).join("")}</ul>` : "";
  return `<li><span class="node-fact ${n.kind}">${esc(n.label)}</span>${rule}${kids}</li>`;
}

const STAGES = { V: "Проверка ввода", D: "Базовые величины", C: "Расчёт и классификация", A: "Оценка ситуации", M: "Рекомендации", K: "Конфликты", F: "Завершение", U: "Пользовательские" };

function chainTable(res) {
  const st = (r) => (r[0] in STAGES ? r[0] : "U");
  const used = [...new Set(res.firings.map((f) => st(f.rule)))];
  const rows = res.firings.map((f) => `<tr data-s="${st(f.rule)}"><td class="n">${f.n}</td>
    <td><span class="stage st-${st(f.rule)}"></span><b>${esc(f.rule)}</b><div class="muted small">${esc(f.module)}</div></td>
    <td>${esc(f.comment)}</td>
    <td><ul>${f.premise_labels.map((x) => `<li>${esc(x)}</li>`).join("")}</ul></td>
    <td><ul>${f.conclusion_labels.map((x) => `<li>${esc(x)}</li>`).join("")}${f.retract_labels.map((x) => `<li class="muted">удалено: ${esc(x)}</li>`).join("")}</ul></td></tr>`).join("");
  return `<details class="chain"><summary>Цепочка сработавших правил — ${res.stats.fired} из ${res.stats.rules_total}</summary>
    <div class="chain-tools"><button class="chip stage-chip active" data-s="">Все</button>${used.map((s) => `<button class="chip stage-chip" data-s="${s}">${STAGES[s]}</button>`).join("")}</div>
    <table class="fire"><thead><tr><th>№</th><th>Правило</th><th>Пояснение</th><th>На основании</th><th>Вывод</th></tr></thead><tbody>${rows}</tbody></table></details>`;
}

/*база знаний*/
let RULES = null;
async function loadRules() {
  RULES = await api("/api/rules");
  const sel = $("#moduleFilter");
  const cur = sel.value;
  sel.innerHTML = `<option value="">Все модули</option>` + RULES.files.map((f) => `<option>${esc(f)}</option>`).join("");
  sel.value = cur;
  $("#fileList").innerHTML = RULES.files.map((f) => {
    const n = RULES.rules.filter((r) => r.module === f).length;
    return `<li>${esc(f)} <span class="muted">${n ? n + " прав." : "факты"}</span></li>`;
  }).join("");
  $("#userFiles").innerHTML = RULES.user_files.length ? RULES.user_files.map((f) =>
    `<div class="uf"><code>${esc(f.name)}</code><span class="muted">${f.rules} прав.</span>
     <button class="btn small danger" data-del="${esc(f.name)}">Удалить</button></div>`).join("") : "Пока нет";
  $$("[data-del]").forEach((b) => b.addEventListener("click", async () => {
    if (!confirm(`Удалить модуль ${b.dataset.del}?`)) return;
    await api("/api/modules/" + encodeURIComponent(b.dataset.del), { method: "DELETE" });
    toast("Модуль удалён"); await loadCatalog(); loadRules();
  }));
  $("#measureCount").textContent = `(${CATALOG.measures.length})`;
  $("#measureList").innerHTML = CATALOG.measures.map((m) =>
    `<div class="mc cat-${m.category}"><code>${esc(m.id)}</code> ${esc(m.title)}</div>`).join("");
  renderRules();
}

function renderRules() {
  const q = $("#ruleSearch").value.toLowerCase();
  const mod = $("#moduleFilter").value;
  const list = RULES.rules.filter((r) => (!mod || r.module === mod) &&
    (!q || (r.name + r.comment + r.text).toLowerCase().includes(q)));
  $("#ruleCount").textContent = `(${list.length} из ${RULES.rules.length})`;
  $("#ruleList").innerHTML = list.map((r) => `<div class="rule ${r.user ? "user" : ""}">
    <div class="rh"><span class="rn">${esc(r.name)}</span><span class="rc">${esc(r.comment)}</span>
    <span class="rm">${esc(r.module)} · s=${r.salience}</span></div><pre>${esc(r.text)}</pre></div>`).join("");
  $$(".rule").forEach((el) => el.addEventListener("click", () => el.classList.toggle("open")));
}
$("#ruleSearch").addEventListener("input", renderRules);
$("#moduleFilter").addEventListener("change", renderRules);
$("#uploadClp").addEventListener("change", async (e) => {
  const fd = new FormData();
  fd.append("file", e.target.files[0]);
  const r = await api("/api/modules/upload", { method: "POST", body: fd });
  e.target.value = "";
  if (r.ok) { toast(`Модуль ${r.file} подключён, правил: ${r.rules}`); await loadCatalog(); loadRules(); }
  else alert("Модуль не загружен:\n\n" + r.errors.join("\n"));
});

/*конструктор*/
function condOptions() {
  const inp = CATALOG.params.map((p) => `<option value="input:${p.id}">${esc(p.label)}</option>`).join("");
  const der = CATALOG.derived.filter((x) => x.values.length || x.kind === "number")
    .map((x) => `<option value="derived:${x.name}">${esc(x.label)}</option>`).join("");
  return `<optgroup label="Параметры ситуации">${inp}</optgroup><optgroup label="Промежуточные выводы">${der}</optgroup>`;
}

function describeVar(key) {
  const [src, name] = key.split(":");
  if (src === "input") {
    const p = CATALOG.params.find((x) => x.id === name);
    if (p.type === "number") return { number: true };
    if (p.type === "bool") return { opts: [["yes", "да"], ["no", "нет"]] };
    return { opts: p.options.map((o, i) => [o, p.labels[i]]) };
  }
  const d = CATALOG.derived.find((x) => x.name === name);
  if (d.kind === "number") return { number: true };
  return { opts: d.values.map((v, i) => [v, d["value-labels"][i] || v]) };
}

function addCond() {
  const row = document.createElement("div");
  row.className = "cond";
  row.innerHTML = `<select class="cv">${condOptions()}</select><select class="co"></select><span class="cval"></span><button type="button" title="Удалить">×</button>`;
  const upd = () => {
    const info = describeVar($(".cv", row).value);
    $(".co", row).innerHTML = info.number
      ? `<option value="gt">&gt;</option><option value="ge">≥</option><option value="lt">&lt;</option><option value="le">≤</option><option value="eq">=</option>`
      : `<option value="in">равно</option><option value="not-in">не равно</option>`;
    $(".cval", row).innerHTML = info.number ? `<input type="number" value="0" style="width:100%">`
      : `<select style="width:100%">${info.opts.map(([v, l]) => `<option value="${v}">${esc(l)}</option>`).join("")}</select>`;
  };
  $(".cv", row).addEventListener("change", upd);
  $("button", row).addEventListener("click", () => row.remove());
  upd();
  $("#bConds").appendChild(row);
}

function buildBuilder() {
  $("#bMeasure").innerHTML = CATALOG.measures.map((m) => `<option value="${m.id}">${esc(m.title)} (${m.id})</option>`).join("");
  $("#mCat").innerHTML = Object.entries(CATALOG.categories).map(([k, v]) => `<option value="${k}">${esc(v)}</option>`).join("");
  if (!$("#bConds").children.length) addCond();
}
$("#bAddCond").addEventListener("click", addCond);
$("#bAction").addEventListener("change", () => ($("#bPriority").style.display = $("#bAction").value === "suppress" ? "none" : ""));

function ruleSpec() {
  return {
    title: $("#bTitle").value, action: $("#bAction").value, measure: $("#bMeasure").value,
    priority: +$("#bPriority").value, reason: $("#bReason").value,
    conditions: $$("#bConds .cond").map((r) => {
      const [source, name] = $(".cv", r).value.split(":");
      return { source, name, op: $(".co", r).value, values: [$(".cval input, .cval select", r).value] };
    }),
  };
}
const showOut = (el, r, okText) => {
  el.innerHTML = (r.ok ? `<div class="ok-box">${okText}</div>` : `<div class="err-box">${r.errors.map(esc).join("\n")}</div>`) +
    (r.code ? `<pre class="code">${esc(r.code)}</pre>` : "");
};
$("#bPreview").addEventListener("click", async () => {
  const r = await api("/api/rules/preview", { method: "POST", body: ruleSpec() });
  showOut($("#bOut"), r, `Правило <b>${esc(r.id)}</b> корректно и готово к сохранению`);
});
$("#bSave").addEventListener("click", async () => {
  const r = await api("/api/rules/save", { method: "POST", body: ruleSpec() });
  showOut($("#bOut"), r, `Правило <b>${esc(r.id)}</b> сохранено в <code>${esc(r.file)}</code> и участвует в выводе`);
  if (r.ok) { toast("Правило добавлено в базу знаний"); loadCatalog(); }
});
$("#mSave").addEventListener("click", async () => {
  const r = await api("/api/measures/save", { method: "POST", body: {
    id: $("#mId").value, category: $("#mCat").value, title: $("#mTitle").value,
    description: $("#mDesc").value, norm: $("#mNorm").value } });
  showOut($("#mOut"), r, `Мера <b>${esc(r.id)}</b> добавлена в каталог`);
  if (r.ok) { toast("Мера добавлена"); loadCatalog(); }
});

/*проверка*/
$("#checkBtn").addEventListener("click", async () => {
  $("#checkOut").innerHTML = `<div class="card"><span class="spinner"></span>Анализ базы знаний и перебор ситуаций… (10–20 с)</div>`;
  const r = await api("/api/check");
  const ic = { ok: "✓", warning: "!", error: "×" };
  let html = `<div class="checks">${r.checks.map((c) => `<div class="chk ${c.level}"><div class="ic">${ic[c.level]}</div>
    <div><b>${esc(c.title)}</b>${c.details ? `<div class="d">${esc(c.details)}</div>` : ""}</div></div>`).join("")}</div>`;
  const pass = r.scenarios.filter((s) => s.ok).length;
  html += `<div class="section-h">Тестовые сценарии: ${pass} из ${r.scenarios.length} пройдено</div>
    <table class="sc"><thead><tr><th>ID</th><th>Сценарий</th><th>z</th><th>Влияние</th><th>Мер</th><th>Правил</th><th>Результат</th></tr></thead><tbody>
    ${r.scenarios.map((s) => `<tr><td>${s.id}</td><td>${esc(s.name)}</td><td>${esc(s.z)}</td><td>${esc(s.impact)}</td><td>${s.measures}</td><td>${s.fired}</td>
      <td class="${s.ok ? "pass" : "fail"}">${s.ok ? "пройден" : "ошибка: " + esc(s.problems.join("; "))}</td></tr>`).join("")}</tbody></table>`;
  $("#checkOut").innerHTML = html;
});

loadCatalog().then(loadScenarios);
