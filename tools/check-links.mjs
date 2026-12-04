#!/usr/bin/env node
// skylogis-docs 상대 링크 검사기
// 모든 .md 파일의 [텍스트](경로) 링크 중 외부 URL·앵커를 뺀 상대 경로가 실제로 있는지 확인한다.
// 사용 (레포 루트에서): node tools/check-links.mjs   → 깨진 링크가 있으면 목록을 출력하고 종료 코드 1
// 코드 블록(```)과 인라인 코드(`...`) 안의 링크는 검사하지 않는다. 의존 패키지 없음 (Node 18+).

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const SKIP = new Set(['.git', 'node_modules']);
const broken = [];
let checked = 0;

const walk = (dir) => {
  for (const name of fs.readdirSync(dir)) {
    if (SKIP.has(name)) continue;
    const p = path.join(dir, name);
    if (fs.statSync(p).isDirectory()) { walk(p); continue; }
    if (!name.endsWith('.md')) continue;
    let inCode = false;
    fs.readFileSync(p, 'utf8').split(/\r?\n/).forEach((line, i) => {
      if (line.trim().startsWith('```')) { inCode = !inCode; return; }
      if (inCode) return;
      const text = line.replace(/`[^`]*`/g, ''); // 인라인 코드 제거
      for (const m of text.matchAll(/\]\(([^)\s]+)\)/g)) {
        const target = m[1].split('#')[0];
        if (!target || /^[a-z]+:/i.test(target)) continue; // http:, https:, mailto: 등
        checked++;
        if (!fs.existsSync(path.resolve(path.dirname(p), decodeURIComponent(target)))) {
          broken.push(`${path.relative(root, p).split(path.sep).join('/')}:${i + 1}  →  ${m[1]}`);
        }
      }
    });
  }
};

walk(root);
if (broken.length) {
  console.log(`깨진 링크 ${broken.length}개 (검사 ${checked}개)`);
  for (const b of broken) console.log('  ' + b);
  process.exit(1);
}
console.log(`깨진 링크 0개 (검사 ${checked}개)`);
