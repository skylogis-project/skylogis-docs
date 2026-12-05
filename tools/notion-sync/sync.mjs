// skylogis-docs → Notion 데이터베이스 한 방향 동기화
//
// 문서(.md) 1개 = 데이터베이스 행 1개. 행은 `경로` 속성으로 찾는다.
//   이름  : 문서 첫 줄 제목(# ...)
//   폴더  : 00-ssot, 01-infra ... (루트 문서는 "루트")
//   경로  : 00-ssot/hosts-and-network.md   ← 행을 찾는 키
//   GitHub: 원본 파일 링크
//   커밋  : 마지막으로 반영한 커밋
//   동기화: 반영 시각
// 바뀐 파일만 다시 쓰고, GitHub에서 지운 파일의 행은 Notion 휴지통으로 보낸다.
// Notion 쪽은 "읽기용 사본"이다. 수정은 GitHub에서 한다.

import { Client } from "@notionhq/client";
import { markdownToBlocks } from "@tryfabric/martian";
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";

const {
  NOTION_TOKEN,
  NOTION_DATABASE_ID,
  BEFORE_SHA = "",
  AFTER_SHA = "HEAD",
  FULL_SYNC = "false",
  REPO_URL = "https://github.com/skylogis-project/skylogis-docs",
  BRANCH = "main",
  DRY_RUN = "",
} = process.env;

const dryRun = DRY_RUN === "1";

// 동기화하지 않을 경로 (CLAUDE.md·GEMINI.md는 AGENTS.md를 import만 하는 파일)
const EXCLUDE_PREFIXES = [".github/", "tools/", "node_modules/"];
const EXCLUDE_FILES = ["CLAUDE.md", "GEMINI.md"];

const PROP = {
  title: "이름",
  folder: "폴더",
  path: "경로",
  url: "GitHub",
  commit: "커밋",
  synced: "동기화",
};

if (!dryRun && (!NOTION_TOKEN || !NOTION_DATABASE_ID)) {
  console.error("NOTION_TOKEN / NOTION_DATABASE_ID 시크릿이 설정되지 않았습니다.");
  process.exit(1);
}

const notion = dryRun ? null : new Client({ auth: NOTION_TOKEN });
const DB_ID = (NOTION_DATABASE_ID || "").replace(/-/g, "");
const commitSha = (() => {
  try { return git("rev-parse", AFTER_SHA); } catch { return AFTER_SHA; }
})();

// ---------- 공통 ----------

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// Notion API 요청 제한(초당 약 3회)과 일시 오류에 대비한 재시도
async function call(fn, label = "") {
  for (let attempt = 1; ; attempt++) {
    try {
      const res = await fn();
      await sleep(340);
      return res;
    } catch (err) {
      const retryable =
        err?.code === "rate_limited" ||
        err?.code === "conflict_error" ||
        [429, 500, 502, 503, 504].includes(err?.status);
      if (!retryable || attempt >= 6) {
        console.error(`  Notion API 오류 (${label}): ${err?.message || err}`);
        throw err;
      }
      await sleep(1000 * 2 ** (attempt - 1));
    }
  }
}

function git(...args) {
  return execFileSync("git", args, { encoding: "utf8" }).trim();
}

const isSynced = (p) =>
  p.toLowerCase().endsWith(".md") &&
  !EXCLUDE_FILES.includes(p) &&
  !EXCLUDE_PREFIXES.some((x) => p.startsWith(x));

const blobUrl = (p) => `${REPO_URL}/blob/${BRANCH}/${p.split("/").map(encodeURIComponent).join("/")}`;

// ---------- 무엇을 동기화할지 ----------

function planChanges() {
  const full = FULL_SYNC === "true" || !BEFORE_SHA || /^0+$/.test(BEFORE_SHA);
  if (!full) {
    try {
      const out = git("diff", "--name-status", "-M", BEFORE_SHA, AFTER_SHA);
      const upserts = new Set();
      const removes = new Set();
      for (const line of out.split("\n").filter(Boolean)) {
        const [status, a, b] = line.split("\t");
        if (status.startsWith("R")) {
          if (isSynced(a)) removes.add(a);
          if (isSynced(b)) upserts.add(b);
        } else if (status === "D") {
          if (isSynced(a)) removes.add(a);
        } else if (isSynced(a)) {
          upserts.add(a);
        }
      }
      return { full: false, upserts: [...upserts], removes: [...removes] };
    } catch {
      console.log("이전 커밋과 비교할 수 없어 전체 동기화로 진행합니다.");
    }
  }
  const all = git("ls-files", "*.md").split("\n").filter(Boolean).filter(isSynced);
  return { full: true, upserts: all, removes: [] };
}

// ---------- Markdown → Notion 블록 ----------

// 첫 줄의 "# 제목"을 행 이름으로 쓰고 본문에서는 뺀다.
function splitTitle(file, markdown) {
  const m = markdown.match(/^﻿?#\s+(.+?)\s*\n/);
  if (m) return { title: m[1].replace(/`/g, ""), body: markdown.slice(m[0].length) };
  return { title: path.basename(file, ".md"), body: markdown };
}

// 비공개 레포라 Notion이 이미지를 불러올 수 없으므로, 상대경로 이미지는 GitHub 링크로 바꾼다.
// (코드 블록 안은 건드리지 않음)
function preprocess(body) {
  let inFence = false;
  return body
    .split("\n")
    .map((line) => {
      if (/^\s*(```|~~~)/.test(line)) inFence = !inFence;
      if (inFence) return line;
      return line.replace(/!\[([^\]]*)\]\((?!https?:)([^)\s]+)\)/g, (_, alt, src) => `[🖼 ${alt || src}](${src})`);
    })
    .join("\n");
}

// 상대 링크(다른 문서, #앵커)를 GitHub 주소로 바꾼다. Notion은 http(s) 주소만 받는다.
function resolveLink(file, url) {
  if (/^https?:/i.test(url)) return url;
  if (/^[a-z][a-z0-9+.-]*:/i.test(url)) return null; // mailto: 등은 Notion이 거부 → 글자만 남김
  if (url.startsWith("#")) return blobUrl(file) + url;
  const [p, hash] = url.split("#");
  const resolved = path.posix.normalize(path.posix.join(path.posix.dirname(file), decodeURI(p)));
  if (resolved.startsWith("..")) return null;
  return blobUrl(resolved) + (hash ? `#${hash}` : "");
}

function fixLinks(file, node) {
  if (Array.isArray(node)) return node.forEach((n) => fixLinks(file, n));
  if (!node || typeof node !== "object") return;
  if (node.type === "text" && node.text?.link?.url) {
    const fixed = resolveLink(file, node.text.link.url);
    if (fixed) node.text.link.url = fixed;
    else delete node.text.link;
  }
  for (const v of Object.values(node)) if (v && typeof v === "object") fixLinks(file, v);
}

function richText(content, link) {
  return { type: "text", text: { content, ...(link ? { link: { url: link } } : {}) } };
}

function headerBlock(file) {
  return {
    object: "block",
    type: "callout",
    callout: {
      icon: { type: "emoji", emoji: "🔄" },
      color: "gray_background",
      rich_text: [
        richText("GitHub에서 자동 동기화된 페이지입니다. 여기서 고치면 다음 동기화 때 덮어써지니, 수정은 GitHub에서 해주세요. 원본: "),
        richText(file, blobUrl(file)),
        richText(` · 커밋 ${commitSha.slice(0, 7)}`),
      ],
    },
  };
}

// Notion은 한 번에 2단계까지만 중첩을 받는다. 더 깊은 목록은 들여쓰기 대신 한 단계로 펼친다.
function limitDepth(blocks, depth = 0) {
  const out = [];
  for (const b of blocks) {
    const body = b[b.type];
    const kids = body?.children;
    if (kids?.length) {
      if (depth >= 1) {
        delete body.children;
        out.push(b, ...limitDepth(kids, depth));
        continue;
      }
      body.children = limitDepth(kids, depth + 1);
    }
    out.push(b);
  }
  return out;
}

function rawFallback(markdown) {
  const chunks = markdown.match(/[\s\S]{1,1900}/g) || [""];
  return chunks.map((c) => ({
    object: "block",
    type: "code",
    code: { language: "markdown", rich_text: [richText(c)] },
  }));
}

function toBlocks(file, body) {
  try {
    const blocks = markdownToBlocks(preprocess(body), {
      strictImageUrls: false,
      notionLimits: { truncate: true },
    });
    fixLinks(file, blocks);
    return limitDepth(blocks);
  } catch (err) {
    console.warn(`  ! ${file}: 변환 실패, 원문을 코드 블록으로 넣습니다 (${err.message})`);
    return rawFallback(body);
  }
}

// ---------- 데이터베이스 ----------

async function ensureSchema() {
  const db = await call(() => notion.databases.retrieve({ database_id: DB_ID }), "DB 조회");
  const have = db.properties;
  const want = {
    [PROP.folder]: { select: {} },
    [PROP.path]: { rich_text: {} },
    [PROP.url]: { url: {} },
    [PROP.commit]: { rich_text: {} },
    [PROP.synced]: { date: {} },
  };
  const missing = Object.fromEntries(Object.entries(want).filter(([k]) => !have[k]));
  const titleName = Object.entries(have).find(([, v]) => v.type === "title")?.[0];
  if (titleName) PROP.title = titleName;
  if (Object.keys(missing).length) {
    await call(() => notion.databases.update({ database_id: DB_ID, properties: missing }), "DB 속성 추가");
    console.log(`DB 속성 추가: ${Object.keys(missing).join(", ")}`);
  }
}

async function findRow(file) {
  const res = await call(
    () =>
      notion.databases.query({
        database_id: DB_ID,
        filter: { property: PROP.path, rich_text: { equals: file } },
        page_size: 5,
      }),
    `행 조회: ${file}`,
  );
  return res.results.find((r) => !r.archived)?.id;
}

function rowProps(file, title) {
  const folder = file.includes("/") ? file.split("/")[0] : "루트";
  return {
    [PROP.title]: { title: [{ text: { content: title.slice(0, 2000) } }] },
    [PROP.folder]: { select: { name: folder } },
    [PROP.path]: { rich_text: [{ text: { content: file } }] },
    [PROP.url]: { url: blobUrl(file) },
    [PROP.commit]: { rich_text: [{ text: { content: commitSha.slice(0, 7) } }] },
    [PROP.synced]: { date: { start: new Date().toISOString() } },
  };
}

async function clearPage(pageId) {
  const ids = [];
  let cursor;
  do {
    const res = await call(
      () => notion.blocks.children.list({ block_id: pageId, start_cursor: cursor, page_size: 100 }),
      "기존 내용 조회",
    );
    for (const b of res.results) {
      if (b.type !== "child_page" && b.type !== "child_database") ids.push(b.id);
    }
    cursor = res.has_more ? res.next_cursor : undefined;
  } while (cursor);
  for (const id of ids) await call(() => notion.blocks.delete({ block_id: id }), "기존 블록 삭제");
}

async function appendBlocks(pageId, blocks) {
  for (let i = 0; i < blocks.length; i += 100) {
    const chunk = blocks.slice(i, i + 100);
    await call(() => notion.blocks.children.append({ block_id: pageId, children: chunk }), "내용 추가");
  }
}

// ---------- 동작 ----------

async function upsert(file) {
  const markdown = fs.readFileSync(file, "utf8").replace(/\r\n/g, "\n");
  const { title, body } = splitTitle(file, markdown);
  const blocks = [headerBlock(file), ...toBlocks(file, body)];
  console.log(`↻ ${file} — "${title}" (${blocks.length}블록)`);
  if (dryRun) return blocks;

  let pageId = await findRow(file);
  if (pageId) {
    await call(() => notion.pages.update({ page_id: pageId, properties: rowProps(file, title) }), "행 속성 갱신");
    await clearPage(pageId);
  } else {
    const page = await call(
      () =>
        notion.pages.create({
          parent: { database_id: DB_ID },
          icon: { type: "emoji", emoji: "📄" },
          properties: rowProps(file, title),
        }),
      `행 생성: ${file}`,
    );
    pageId = page.id;
  }
  try {
    await appendBlocks(pageId, blocks);
  } catch {
    console.warn(`  ! ${file}: Notion이 블록 구조를 거부해 원문으로 넣습니다`);
    await clearPage(pageId);
    await appendBlocks(pageId, [headerBlock(file), ...rawFallback(body)]);
  }
}

async function remove(file) {
  console.log(`🗑 ${file}`);
  if (dryRun) return;
  const pageId = await findRow(file);
  if (pageId) await call(() => notion.pages.update({ page_id: pageId, archived: true }), `행 보관: ${file}`);
}

const plan = planChanges();
console.log(
  `${plan.full ? "전체" : "변경분"} 동기화: 반영 ${plan.upserts.length}개, 삭제 ${plan.removes.length}개${dryRun ? " (DRY RUN)" : ""}`,
);

if (!dryRun) await ensureSchema();

let failed = 0;
const converted = {};
for (const f of plan.removes) {
  try { await remove(f); } catch { failed++; }
}
for (const f of plan.upserts) {
  try { converted[f] = await upsert(f); } catch { failed++; }
}

if (dryRun && process.env.DRY_RUN_DUMP) fs.writeFileSync(process.env.DRY_RUN_DUMP, JSON.stringify(converted));

if (failed) {
  console.error(`${failed}개 파일 동기화 실패`);
  process.exit(1);
}
console.log("완료");
