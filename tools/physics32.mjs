// The Kubb Engine's C physics (native/engine, vendored, 64-bit numbers) as the Playdate
// needs it: 32-bit numbers, as its Lua has. Every type, constant and maths function is
// changed to its 32-bit twin and nothing else, so the C does the same operations as
// source/core does in the Playdate's own Lua. The Makefile runs it into build/native.
//   node tools/physics32.mjs <from> <to>
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const MATHS = 'sin|cos|tan|asin|acos|atan|atan2|exp|log|log2|pow|fmod';
// a comment or a string is kept as it is; then what each match becomes
const TOKEN = new RegExp([
  String.raw`(?<keep>\/\/[^\n]*|\/\*[\s\S]*?\*\/|"(?:\\.|[^"\\\n])*")`,
  String.raw`(?<nil>UINT64_C\(0x7ff8000000c0bb00\))`,
  String.raw`\b(?<type>double|int64_t|uint64_t|INT64_MIN|HUGE_VAL)\b`,
  String.raw`\b(?<built>__builtin_(?:sqrt|fabs|floor|ceil))\b`,
  String.raw`(?<![\w.>])(?<fn>${MATHS})(?=\()`,
  String.raw`(?<![\w.])(?<num>(?:\d+\.\d*|\.\d+)(?:[eE][+-]?\d+)?|\d+[eE][+-]?\d+)(?![\w.])`,
].join('|'), 'g');
const TYPES = { double: 'float', int64_t: 'int32_t', uint64_t: 'uint32_t', INT64_MIN: 'INT32_MIN', HUGE_VAL: 'HUGE_VALF' };

export function to32(text) {
  const out = text.replace(TOKEN, (all, ...rest) => {
    const g = rest.at(-1);
    if (g.keep !== undefined) return all;
    if (g.nil) return 'UINT32_C(0x7fc0bb00)';
    if (g.type) return TYPES[g.type];
    return all + 'f';   // __builtin_sqrtf, sinf, 0.5f
  });
  const code = out.replace(/\/\/[^\n]*|\/\*[\s\S]*?\*\/|"(?:\\.|[^"\\\n])*"/g, '');
  const left = code.match(/\b(?:double|u?int64_t|U?INT64_\w+|0x[\da-fA-F.]+[pP][+-]?\d+|HUGE_VAL|long)\b/);
  if (left) throw new Error(`64-bit code this tool does not know: ${left[0]}`);
  for (const [n] of code.matchAll(/(?<![\w.])\d{10,}(?![\w.])/g))
    if (Number(n) > 0x7fffffff) throw new Error(`${n} does not fit in 32 bits`);
  return out;
}

if (process.argv[1] && fs.realpathSync(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const [from, to] = process.argv.slice(2);
  if (!from || !to) { console.error('usage: node tools/physics32.mjs <from> <to>'); process.exit(2); }
  fs.mkdirSync(to, { recursive: true });
  for (const f of fs.readdirSync(from).filter((n) => n.endsWith('.h')))
    fs.writeFileSync(path.join(to, f), to32(fs.readFileSync(path.join(from, f), 'utf8')));
}
