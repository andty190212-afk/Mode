// Расписание 9Б (1 смена) — виджет для iPhone
// Работает в бесплатном приложении Scriptable (App Store).
// Показывает текущий урок, следующий урок, время начала/конца и кабинет.

// ───────── РАСПИСАНИЕ 9Б ─────────
// [предмет, кабинет]
const SCHEDULE = {
  1: [ // Понедельник
    ["Алгебра", "207"],
    ["История Кырг.", "108"],
    ["История рел.", "205"],
    ["Кырг. язык", "103/203"],
    ["Информатика", "208"],
    ["Англ. язык", "027/311"],
    ["Русс. язык", "204"],
  ],
  2: [ // Вторник
    ["Технология", "208"],
    ["Технология", "208"],
    ["Кырг. язык", "107/206"],
    ["Физика", "109"],
    ["Биология", "204"],
    ["География", "207"],
    ["Геометрия", "205"],
  ],
  3: [ // Среда
    ["Русс. язык", "201"],
    ["Алгебра", "108"],
    ["Англ. язык", "027/311"],
    ["Биология", "204"],
    ["Кырг. язык", "107/207"],
    ["Литература", "201"],
    ["Физ-ра", ""],
  ],
  4: [ // Четверг
    ["Обществознание", "105"],
    ["Русс. язык", "204"],
    ["Алгебра", "201"],
    ["Геометрия", "106"],
    ["Физ-ра", ""],
    ["Химия", "106"],
    ["История", "108"],
  ],
  5: [ // Пятница
    ["Литература", "205"],
    ["История", "108"],
    ["Физика", "109"],
    ["Вероятность", "206"],
    ["ОБЗР", "208"],
    ["Кырг. лит-ра", "108"],
    ["География", "207"],
  ],
  6: [ // Суббота
    ["Англ. язык", "103/203"],
    ["Химия", "204"],
    ["Матем. ОГЭ", "106"],
    ["Русс. яз. ОГЭ", "106"],
  ],
};

// ───────── ЗВОНКИ (1 смена) ─────────
const BELLS = [
  ["8:00", "8:40"],
  ["8:50", "9:30"],
  ["9:40", "10:20"],
  ["10:30", "11:10"],
  ["11:30", "12:10"], // после большой перемены 11:10–11:30
  ["12:20", "13:00"],
  ["13:10", "13:50"],
];

// Суббота: перемены по 5 минут, большая перемена 20 минут после 4 урока
const SAT_BELLS = [
  ["8:00", "8:40"],
  ["8:45", "9:25"],
  ["9:30", "10:10"],
  ["10:15", "10:55"],
  ["11:15", "11:55"], // после большой перемены 10:55–11:15
  ["12:00", "12:40"],
  ["12:45", "13:25"],
];

const DAY_NAMES = ["Воскресенье", "Понедельник", "Вторник", "Среда", "Четверг", "Пятница", "Суббота"];
const DAY_SHORT = ["вс", "пн", "вт", "ср", "чт", "пт", "сб"];

// ───────── ЦВЕТА ─────────
const C = {
  bg1: new Color("#1B2440"),
  bg2: new Color("#0E1324"),
  text: Color.white(),
  dim: new Color("#FFFFFF", 0.55),
  faint: new Color("#FFFFFF", 0.3),
  now: new Color("#4ADE80"),
  next: new Color("#60A5FA"),
  brk: new Color("#FBBF24"),
};

// ───────── ЛОГИКА ─────────
function at(base, hm) {
  const [h, m] = hm.split(":").map(Number);
  const d = new Date(base);
  d.setHours(h, m, 0, 0);
  return d;
}

function lessonsFor(date) {
  const list = SCHEDULE[date.getDay()] || [];
  const bells = date.getDay() === 6 ? SAT_BELLS : BELLS;
  return list.map(([subject, room], i) => ({
    n: i + 1,
    subject,
    room,
    start: at(date, bells[i][0]),
    end: at(date, bells[i][1]),
  }));
}

function nextSchoolDay(now) {
  for (let k = 1; k <= 7; k++) {
    const d = new Date(now);
    d.setDate(d.getDate() + k);
    const l = lessonsFor(d);
    if (l.length) return { date: d, lessons: l };
  }
  return null;
}

// Возвращает состояние: before | lesson | break | done | off
function getState(now) {
  const today = lessonsFor(now);
  for (let i = 0; i < today.length; i++) {
    const l = today[i];
    if (now < l.start) {
      return { kind: i === 0 ? "before" : "break", next: l, today, until: l.start };
    }
    if (now < l.end) {
      return { kind: "lesson", cur: l, next: today[i + 1] || null, today, until: l.end };
    }
  }
  const nd = nextSchoolDay(now);
  return {
    kind: today.length ? "done" : "off",
    today,
    nextDay: nd,
    next: nd ? nd.lessons[0] : null,
    until: null,
  };
}

const t = (d) => `${d.getHours()}:${String(d.getMinutes()).padStart(2, "0")}`;
const range = (l) => `${t(l.start)}–${t(l.end)}`;
const roomStr = (l) => (l.room ? `каб. ${l.room}` : "спортзал");

// ───────── ВИДЖЕТ ─────────
function txt(stack, s, size, color, bold = false) {
  const el = stack.addText(s);
  el.font = bold ? Font.boldSystemFont(size) : Font.systemFont(size);
  el.textColor = color;
  el.lineLimit = 1;
  el.minimumScaleFactor = 0.6;
  return el;
}

function timer(stack, date, size, color, prefix) {
  const row = stack.addStack();
  row.centerAlignContent();
  txt(row, prefix, size, C.dim);
  const d = row.addDate(date);
  d.applyTimerStyle();
  d.font = Font.semiboldMonospacedSystemFont(size);
  d.textColor = color;
  d.lineLimit = 1;
}

function header(w, now, family) {
  const h = w.addStack();
  h.centerAlignContent();
  txt(h, "9Б", family === "small" ? 13 : 14, C.text, true);
  h.addSpacer();
  const day = family === "small" ? DAY_SHORT[now.getDay()] : DAY_NAMES[now.getDay()];
  txt(h, `${day}, ${now.getDate()}.${String(now.getMonth() + 1).padStart(2, "0")}`, 12, C.dim);
}

// Блок «Сейчас»
function nowBlock(stack, st, big) {
  const s = stack.addStack();
  s.layoutVertically();
  const T = big ? 20 : 16;

  if (st.kind === "lesson") {
    txt(s, `СЕЙЧАС · ${st.cur.n} урок`, 10, C.now, true);
    txt(s, st.cur.subject, T, C.text, true);
    txt(s, `${range(st.cur)} · ${roomStr(st.cur)}`, 12, C.dim);
    timer(s, st.until, 12, C.now, "осталось ");
  } else if (st.kind === "break") {
    const big11 = st.next.n === 5;
    txt(s, big11 ? "БОЛЬШАЯ ПЕРЕМЕНА" : "ПЕРЕМЕНА", 10, C.brk, true);
    txt(s, `до ${t(st.next.start)}`, T, C.text, true);
    timer(s, st.until, 12, C.brk, "звонок через ");
  } else if (st.kind === "before") {
    txt(s, "ДО НАЧАЛА УРОКОВ", 10, C.brk, true);
    txt(s, `Первый в ${t(st.next.start)}`, T, C.text, true);
    if (st.until - new Date() < 3 * 3600 * 1000) timer(s, st.until, 12, C.brk, "через ");
  } else {
    txt(s, st.kind === "done" ? "УРОКИ ЗАКОНЧИЛИСЬ" : "ВЫХОДНОЙ", 10, C.brk, true);
    txt(s, st.kind === "done" ? "Можно отдыхать 🎉" : "Уроков нет 😴", T, C.text, true);
  }
}

// Блок «Далее»
function nextBlock(stack, st) {
  const s = stack.addStack();
  s.layoutVertically();
  const l = st.next;
  if (!l) {
    txt(s, "ДАЛЕЕ", 10, C.next, true);
    txt(s, "Это последний урок", 14, C.text, true);
    return;
  }
  let label = `ДАЛЕЕ · ${l.n} урок`;
  if (st.kind === "done" || st.kind === "off") {
    label = `${DAY_NAMES[st.nextDay.date.getDay()].toUpperCase()} · ${l.n} урок`;
  }
  txt(s, label, 10, C.next, true);
  txt(s, l.subject, 15, C.text, true);
  txt(s, `${range(l)} · ${roomStr(l)}`, 12, C.dim);
}

// Список уроков дня (для большого виджета)
function dayList(w, st, now) {
  const showToday = st.kind !== "done" && st.kind !== "off";
  const lessons = showToday ? st.today : st.nextDay ? st.nextDay.lessons : [];
  const title = showToday ? "Сегодня" : st.nextDay ? DAY_NAMES[st.nextDay.date.getDay()] : "";
  txt(w, title.toUpperCase(), 10, C.dim, true);
  w.addSpacer(4);
  for (const l of lessons) {
    const row = w.addStack();
    row.centerAlignContent();
    const isCur = st.kind === "lesson" && st.cur.n === l.n;
    const isPast = showToday && now >= l.end;
    const color = isCur ? C.now : isPast ? C.faint : C.text;
    const n = txt(row, `${l.n}`, 13, isCur ? C.now : C.dim, true);
    n.font = Font.boldMonospacedSystemFont(13);
    row.addSpacer(8);
    txt(row, l.subject, 13, color, isCur);
    row.addSpacer();
    txt(row, `${roomStr(l).replace("каб. ", "")}  ${range(l)}`, 11, isPast ? C.faint : C.dim);
    w.addSpacer(3);
  }
}

// Компактный вид для экрана блокировки (виджеты под часами / внизу)
function buildAccessory(family, st) {
  const w = new ListWidget();
  w.setPadding(0, 0, 0, 0);
  const W = Color.white();
  const D = new Color("#FFFFFF", 0.7);
  const nextStr = (l, withDay) =>
    l ? `→ ${withDay ? DAY_SHORT[l.start.getDay()] + " " : ""}${l.subject} ${t(l.start)}${l.room ? " · " + l.room : ""}` : "→ это последний урок";

  if (family === "accessoryInline") {
    let s;
    if (st.kind === "lesson") s = `${st.cur.subject} до ${t(st.cur.end)}`;
    else if (st.kind === "break" || st.kind === "before") s = `${st.next.subject} в ${t(st.next.start)}`;
    else s = st.next ? `${DAY_SHORT[st.next.start.getDay()]}: ${st.next.subject} ${t(st.next.start)}` : "Уроков нет";
    txt(w, s, 12, W);
    return w;
  }

  if (family === "accessoryCircular") {
    w.addAccessoryWidgetBackground = true;
    const c = w.addStack();
    c.layoutVertically();
    const top = c.addStack(); top.addSpacer();
    const bot = c.addStack(); bot.addSpacer();
    if (st.kind === "lesson") {
      txt(top, `${st.cur.n} ур`, 15, W, true);
      txt(bot, t(st.cur.end), 11, D);
    } else if (st.kind === "break" || st.kind === "before") {
      txt(top, "↗", 15, W, true);
      txt(bot, t(st.next.start), 11, D);
    } else {
      txt(top, "—", 15, W, true);
      txt(bot, "отдых", 10, D);
    }
    top.addSpacer(); bot.addSpacer();
    return w;
  }

  // accessoryRectangular — 3 строки
  if (st.kind === "lesson") {
    txt(w, `${st.cur.n}. ${st.cur.subject}`, 14, W, true);
    txt(w, `${range(st.cur)} · ${st.cur.room || "спортзал"}`, 12, D);
    txt(w, nextStr(st.next, false), 12, D);
  } else if (st.kind === "break") {
    txt(w, st.next.n === 5 ? "Большая перемена" : "Перемена", 14, W, true);
    timer(w, st.until, 12, W, "звонок через ");
    txt(w, nextStr(st.next, false), 12, D);
  } else if (st.kind === "before") {
    txt(w, `Уроки с ${t(st.next.start)}`, 14, W, true);
    txt(w, `1. ${st.next.subject}`, 12, D);
    txt(w, `${range(st.next)} · ${st.next.room || "спортзал"}`, 12, D);
  } else {
    txt(w, st.kind === "done" ? "Уроки закончились" : "Выходной", 14, W, true);
    txt(w, nextStr(st.next, true), 12, D);
  }
  return w;
}

function build(family) {
  const now = new Date();
  const st = getState(now);
  if (family && family.startsWith("accessory")) {
    const a = buildAccessory(family, st);
    const r = st.until || new Date(now.getTime() + 60 * 60 * 1000);
    a.refreshAfterDate = new Date(r.getTime() + 5 * 1000);
    return a;
  }
  const w = new ListWidget();
  const g = new LinearGradient();
  g.colors = [C.bg1, C.bg2];
  g.locations = [0, 1];
  w.backgroundGradient = g;
  w.setPadding(12, 14, 12, 14);

  header(w, now, family);
  w.addSpacer(family === "small" ? 6 : 8);

  if (family === "small") {
    nowBlock(w, st, false);
    w.addSpacer();
    nextBlock(w, st);
  } else if (family === "medium") {
    const row = w.addStack();
    row.topAlignContent();
    nowBlock(row, st, true);
    row.addSpacer();
    const r = row.addStack();
    r.size = new Size(130, 0);
    nextBlock(r, st);
    w.addSpacer();
  } else {
    nowBlock(w, st, true);
    w.addSpacer(10);
    nextBlock(w, st);
    w.addSpacer(12);
    dayList(w, st, now);
    w.addSpacer();
  }

  // Обновить виджет ровно к следующему звонку
  const refresh = st.until || new Date(now.getTime() + 60 * 60 * 1000);
  w.refreshAfterDate = new Date(refresh.getTime() + 5 * 1000);
  return w;
}

// ───────── ЗАПУСК ─────────
if (config.runsInWidget) {
  Script.setWidget(build(config.widgetFamily));
} else {
  // Предпросмотр при запуске в приложении
  await build("large").presentLarge();
}
Script.complete();
