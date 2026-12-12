#!/usr/bin/env node
// Генератор сайтов для клиентов.
// Каждый файл clients/<имя>.json превращается в готовый сайт dist/<имя>/index.html.
// Запуск: node generate.js

const fs = require("fs");
const path = require("path");

const root = __dirname;
const template = fs.readFileSync(path.join(root, "template", "index.html"), "utf8");
const clientsDir = path.join(root, "clients");
const distDir = path.join(root, "dist");

const esc = (s) =>
  String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));

function render(c) {
  const services = (c.services || [])
    .map((s) => `<div class="card"><h3>${esc(s.title)}</h3><div class="price">${esc(s.price)}</div><p>${esc(s.text)}</p></div>`)
    .join("");
  const reviews = (c.reviews || [])
    .map((r) => `<div class="card"><p>«${esc(r.text)}»</p><span>— ${esc(r.author)}</span></div>`)
    .join("");
  const values = {
    name: esc(c.name),
    tagline: esc(c.tagline),
    about: esc(c.about),
    color: /^#[0-9a-fA-F]{3,8}$/.test(c.color || "") ? c.color : "#2563eb",
    phone: esc(c.phone),
    phoneLink: esc(String(c.phone || "").replace(/[^\d+]/g, "")),
    bookingLink: esc(c.bookingLink || "#"),
    cta: esc(c.cta || "Записаться"),
    address: esc(c.address),
    hours: esc(c.hours),
    year: new Date().getFullYear(),
    services,
    reviews,
  };
  return template.replace(/\{\{(\w+)\}\}/g, (_, k) => (k in values ? values[k] : ""));
}

fs.mkdirSync(distDir, { recursive: true });
const files = fs.readdirSync(clientsDir).filter((f) => f.endsWith(".json"));
const links = [];
for (const file of files) {
  const slug = path.basename(file, ".json");
  const client = JSON.parse(fs.readFileSync(path.join(clientsDir, file), "utf8"));
  const out = path.join(distDir, slug);
  fs.mkdirSync(out, { recursive: true });
  fs.writeFileSync(path.join(out, "index.html"), render(client));
  links.push(`<li><a href="${slug}/">${esc(client.name)}</a></li>`);
  console.log(`✔ dist/${slug}/index.html`);
}

// Ваша собственная страница-предложение становится главной страницей dist/
fs.copyFileSync(path.join(root, "offer", "index.html"), path.join(distDir, "index.html"));
fs.writeFileSync(
  path.join(distDir, "portfolio.html"),
  `<!DOCTYPE html><html lang="ru"><head><meta charset="UTF-8"><title>Портфолио</title></head><body style="font-family:system-ui;padding:40px"><h1>Примеры сайтов</h1><ul>${links.join("")}</ul></body></html>`
);
console.log(`Готово: ${files.length} сайт(ов) в папке dist/`);
