#!/usr/bin/env node
// Regenerates docs/public/llms-full.txt from the markdown sources under docs/.
//
// Usage:
//   node scripts/generate-llms.mjs          # rewrite docs/public/llms-full.txt
//   node scripts/generate-llms.mjs --check  # exit 1 if the file is stale
import { readFile, writeFile } from 'node:fs/promises';
import { readdirSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.dirname(path.dirname(fileURLToPath(import.meta.url)));
const docsDir = path.join(root, 'docs');

// Section order defines the document order in llms-full.txt.
const sections = ['index.md', 'guide', 'internals', 'testing', 'lints'];

function collect(entry) {
  const full = path.join(docsDir, entry);
  if (entry.endsWith('.md')) return [full];
  return readdirSync(full)
    .filter((name) => name.endsWith('.md'))
    .sort()
    .map((name) => path.join(full, name));
}

const files = sections.flatMap(collect);

let out = '# flutter_compositions — full documentation for LLMs\n';
for (const file of files) {
  const rel = path.relative(docsDir, file);
  const content = await readFile(file, 'utf8');
  out += `\n\n---\n# Source: ${rel}\n---\n\n${content.trim()}\n`;
}

const target = path.join(docsDir, 'public', 'llms-full.txt');

if (process.argv.includes('--check')) {
  const current = await readFile(target, 'utf8').catch(() => '');
  if (current !== out) {
    console.error(
      'docs/public/llms-full.txt is out of date. Run: node scripts/generate-llms.mjs',
    );
    process.exit(1);
  }
  console.log('docs/public/llms-full.txt is up to date.');
} else {
  await writeFile(target, out);
  console.log(`Wrote ${path.relative(root, target)} (${out.length} bytes)`);
}
