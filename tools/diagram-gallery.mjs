#!/usr/bin/env node
// skylogis-docs 다이어그램 갤러리 생성기
//
// 레포 안 모든 .md 파일의 ```mermaid 블록을 모아 한 페이지(diagram-gallery.html)로 만든다.
// 브라우저에서 열면 문서·절 단위 목차와 함께 전부 렌더링되고, 문법 오류가 있는 그림은 빨갛게 표시된다.
//
// 사용 (레포 루트에서):
//   node tools/diagram-gallery.mjs          → diagram-gallery.html 생성
//   node tools/diagram-gallery.mjs --list   → 생성 후 다이어그램 위치 목록 출력 (검증 아님, 렌더 검증은 브라우저에서)
//
// 의존 패키지 없음 (Node 18+). 렌더링은 페이지가 jsDelivr CDN의 Mermaid 11을 불러와서 한다.
// 생성 파일은 .gitignore 대상이다. 문서가 바뀌면 다시 생성한다.

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const outFile = path.join(root, 'diagram-gallery.html');
const SKIP = new Set(['.git', 'node_modules', 'tools']);

const collect = () => {
  const items = [];
  const walk = (dir) => {
    for (const name of fs.readdirSync(dir).sort()) {
      if (SKIP.has(name)) continue;
      const p = path.join(dir, name);
      if (fs.statSync(p).isDirectory()) { walk(p); continue; }
      if (!name.endsWith('.md')) continue;
      const rel = path.relative(root, p).split(path.sep).join('/');
      const lines = fs.readFileSync(p, 'utf8').replace(/\r\n/g, '\n').split('\n');
      const title = (lines.find((l) => l.startsWith('# ')) || rel).replace(/^#\s+/, '');
      let heading = '';
      let n = 0;
      for (let i = 0; i < lines.length; i++) {
        const l = lines[i];
        if (/^#{2,4}\s/.test(l)) heading = l.replace(/^#+\s+/, '');
        if (l.trim() !== '```mermaid') continue;
        const body = [];
        let j = i + 1;
        while (j < lines.length && lines[j].trim() !== '```') body.push(lines[j++]);
        items.push({ file: rel, title, heading, n: ++n, line: i + 1, code: body.join('\n') });
        i = j;
      }
    }
  };
  walk(root);
  return items;
};

const items = collect();
const folders = [...new Set(items.map((it) => it.file.includes('/') ? it.file.split('/')[0] : '(root)'))];
const generatedAt = new Date().toISOString().replace('T', ' ').slice(0, 16) + ' UTC';

const html = `<!doctype html>
<html lang="ko">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>skylogis-docs 다이어그램 갤러리</title>
<style>
  :root { --bg:#f7f8fa; --card:#fff; --ink:#1f2933; --muted:#6b7785; --line:#e2e6ea; --accent:#2457c5; --bad:#c0392b; }
  * { box-sizing: border-box; }
  body { margin:0; font-family: "Pretendard","Noto Sans KR","Malgun Gothic",system-ui,sans-serif; background:var(--bg); color:var(--ink); }
  header { position:sticky; top:0; z-index:5; background:var(--card); border-bottom:1px solid var(--line); padding:12px 20px; display:flex; gap:16px; align-items:center; flex-wrap:wrap; }
  header h1 { font-size:17px; margin:0; }
  header .meta { color:var(--muted); font-size:13px; }
  header input { margin-left:auto; padding:6px 10px; border:1px solid var(--line); border-radius:6px; min-width:220px; font:inherit; }
  #status { font-size:13px; padding:3px 8px; border-radius:10px; background:#eef2f7; }
  #status.bad { background:#fde2e2; color:var(--bad); }
  .wrap { display:grid; grid-template-columns: 280px 1fr; }
  nav { position:sticky; top:56px; height:calc(100vh - 56px); overflow:auto; border-right:1px solid var(--line); padding:12px 10px 40px; font-size:13px; background:var(--card); }
  nav h2 { font-size:12px; color:var(--muted); margin:14px 6px 4px; text-transform:uppercase; letter-spacing:.04em; }
  nav a { display:block; padding:3px 6px; color:var(--ink); text-decoration:none; border-radius:4px; }
  nav a:hover { background:#eef2f7; }
  nav a.bad { color:var(--bad); }
  main { padding:16px 24px 80px; min-width:0; }
  section.doc { margin-bottom:28px; }
  section.doc > h2 { font-size:16px; margin:24px 0 8px; }
  section.doc > h2 small { color:var(--muted); font-weight:normal; font-size:12px; margin-left:6px; }
  .card { background:var(--card); border:1px solid var(--line); border-radius:8px; padding:12px 14px; margin:10px 0; }
  .card h3 { font-size:14px; margin:0 0 8px; display:flex; gap:8px; align-items:baseline; }
  .card h3 .src { color:var(--muted); font-weight:normal; font-size:12px; }
  .card .diagram { overflow:auto; text-align:center; }
  .card .diagram svg { max-width:100%; height:auto; }
  .card.bad { border-color:var(--bad); }
  .card pre.err { color:var(--bad); white-space:pre-wrap; font-size:12px; }
  .card details { margin-top:6px; font-size:12px; color:var(--muted); }
  .card details pre { background:#f2f4f7; padding:8px; border-radius:6px; overflow:auto; color:var(--ink); }
  .hidden { display:none; }
  @media (max-width: 900px) { .wrap { grid-template-columns: 1fr; } nav { display:none; } }
</style>
</head>
<body>
<header>
  <h1>skylogis-docs 다이어그램 갤러리</h1>
  <span class="meta">${items.length}개 · ${new Set(items.map((i) => i.file)).size}개 문서 · 생성 ${generatedAt}</span>
  <span id="status">렌더링 중…</span>
  <input id="q" type="search" placeholder="문서·절 이름으로 찾기">
</header>
<div class="wrap">
  <nav id="toc"></nav>
  <main id="main"></main>
</div>
<script type="module">
import mermaid from 'https://cdn.jsdelivr.net/npm/mermaid@11/dist/mermaid.esm.min.mjs';
mermaid.initialize({ startOnLoad: false, securityLevel: 'strict', theme: 'default' });

const items = ${JSON.stringify(items).replace(/</g, '\\u003c')};
const folders = ${JSON.stringify(folders)};
const esc = (s) => s.replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
const main = document.getElementById('main');
const toc = document.getElementById('toc');

const byFile = new Map();
for (const it of items) { if (!byFile.has(it.file)) byFile.set(it.file, []); byFile.get(it.file).push(it); }

for (const folder of folders) {
  toc.insertAdjacentHTML('beforeend', '<h2>' + esc(folder) + '</h2>');
  for (const [file, list] of byFile) {
    const f = file.includes('/') ? file.split('/')[0] : '(root)';
    if (f !== folder) continue;
    const docId = 'doc-' + file.replace(/[^a-z0-9]/gi, '-');
    toc.insertAdjacentHTML('beforeend', '<a href="#' + docId + '" data-doc="' + esc(file) + '"><b>' + esc(list[0].title) + '</b></a>');
    const sec = document.createElement('section');
    sec.className = 'doc'; sec.id = docId; sec.dataset.search = (file + ' ' + list[0].title + ' ' + list.map((i) => i.heading).join(' ')).toLowerCase();
    sec.innerHTML = '<h2>' + esc(list[0].title) + '<small>' + esc(file) + '</small></h2>';
    for (const it of list) {
      const id = docId + '-' + it.n;
      toc.insertAdjacentHTML('beforeend', '<a href="#' + id + '" id="toc-' + id + '">&nbsp;&nbsp;' + esc(it.heading || '#' + it.n) + '</a>');
      sec.insertAdjacentHTML('beforeend',
        '<div class="card" id="' + id + '"><h3>' + esc(it.heading || '(절 없음)') +
        '<span class="src">' + esc(file) + ':' + it.line + '</span></h3>' +
        '<div class="diagram"></div><details><summary>Mermaid 원문</summary><pre>' + esc(it.code) + '</pre></details></div>');
    }
    main.append(sec);
  }
}

let ok = 0; const bad = [];
for (const [i, it] of items.entries()) {
  const id = 'doc-' + it.file.replace(/[^a-z0-9]/gi, '-') + '-' + it.n;
  const card = document.getElementById(id);
  try {
    const { svg } = await mermaid.render('m' + i, it.code);
    card.querySelector('.diagram').innerHTML = svg;
    ok++;
  } catch (e) {
    card.classList.add('bad');
    card.querySelector('.diagram').innerHTML = '<pre class="err">' + esc(String((e && e.message) || e)) + '</pre>';
    document.getElementById('toc-' + id).classList.add('bad');
    bad.push(it.file + ':' + it.line);
  }
}
const st = document.getElementById('status');
st.textContent = bad.length ? '오류 ' + bad.length + '개 · 정상 ' + ok + '개' : '전체 ' + ok + '개 정상';
if (bad.length) st.classList.add('bad');
window.__gallery = { ok, bad };

document.getElementById('q').addEventListener('input', (e) => {
  const q = e.target.value.trim().toLowerCase();
  for (const sec of main.querySelectorAll('section.doc')) sec.classList.toggle('hidden', q && !sec.dataset.search.includes(q));
});
</script>
</body>
</html>
`;

fs.writeFileSync(outFile, html);
console.log(`diagram-gallery.html 생성: 다이어그램 ${items.length}개 / 문서 ${new Set(items.map((i) => i.file)).size}개`);
if (process.argv.includes('--list')) for (const it of items) console.log(`${it.file}:${it.line}  ${it.heading}`);
