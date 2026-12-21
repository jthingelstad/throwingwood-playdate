// The performance check against its baseline (docs/notes/performance.md, "Current budgets
// and baselines").
//
//   node tools/perf-compare.mjs <perf.json|perf.txt> [--baseline telemetry/perf-baseline.json]
//   node tools/perf-compare.mjs <perf.json|perf.txt> --write [--source <note>]
//
// The run is the perf.json perfbench writes at its end (game 3.3), or the perf.txt of an
// older build (its last run's throws and aim lines are read; such a file is from the
// device). It is held against the baseline of the same machine ("device" or
// "simulator"): the two run different floating point and clocks, so nothing is compared
// across them. Fails when, for a throw or aim case in the baseline:
//   - a count moves: toppled at all, physics steps by more than STEPS (a fraction);
//   - a time gets worse: frame, update or draw ms past the baseline by more than SLOWER
//     (a fraction) plus SLACK ms. Faster passes, with a note to move the baseline. Times
//     are compared on the device only: the Simulator's follow the host and its load.
// --write puts the run in as its machine's baseline.
import { readFileSync, writeFileSync, existsSync } from 'node:fs';

export const STEPS = 0.05;
export const SLOWER = 0.15;
export const SLACK = 1.0;
const TIMES = ['frameMean', 'update', 'draw'];
const DEFAULT_BASELINE = 'telemetry/perf-baseline.json';

const num = s => Number(s);

// The last perfbench run in a perf.txt, in perf.json's shape.
export function parseText(text) {
  const heads = [...text.matchAll(/^perfbench \d{4}-/gm)];
  const block = heads.length ? text.slice(heads[heads.length - 1].index) : text;
  const head = block.match(/^perfbench (\S+ \S+); version (\S+) \((\S+)\); build (\d+)/m);
  const run = { machine: 'device', throws: {}, aim: {} };
  if (head) Object.assign(run, { date: head[1], version: head[2], engine: head[3], build: num(head[4]) });
  const lines = block.split('\n');
  for (let i = 0; i < lines.length; i++) {
    const a = lines[i].match(/^ {2}(.{10}) toppled (\d+) .*?; rest ([\d.]+) .*?live flight frames (\d+) .*?frame ms mean ([\d.]+) .*? max ([\d.]+)/);
    if (a) {
      const b = (lines[i + 1] || '').match(/update ms mean ([\d.]+) .*?draw ms mean ([\d.]+) .*?starved (\d+) .*?steps (\d+) .*?max (\d+) \[/);
      const t = { toppled: num(a[2]), rest: num(a[3]), frames: num(a[4]), frameMean: num(a[5]), frameMax: num(a[6]) };
      if (b) Object.assign(t, { update: num(b[1]), draw: num(b[2]), starved: num(b[3]), steps: num(b[4]), memMax: num(b[5]) });
      run.throws[a[1].trim()] = t;
      continue;
    }
    const m = lines[i].match(/^ {2}(kubb \d+m) +\d+ frames: update \(replan\) ([\d.]+) ms .*?draw ([\d.]+) ms/);
    if (m) run.aim[m[1]] = { update: num(m[2]), draw: num(m[3]) };
  }
  return run;
}

export function load(path) {
  const text = readFileSync(path, 'utf8');
  return text.trimStart().startsWith('{') ? JSON.parse(text) : parseText(text);
}

// Lines of the comparison and whether it failed.
export function compare(run, base) {
  const out = [];
  let failed = false;
  const bad = msg => { failed = true; out.push('FAIL ' + msg); };
  for (const [kind, cases] of [['throw', 'throws'], ['aim', 'aim']]) {
    for (const [name, want] of Object.entries(base[cases] || {})) {
      const got = (run[cases] || {})[name];
      if (!got) { bad(`${kind} ${name}: not in the run`); continue; }
      if (want.toppled !== undefined && got.toppled !== want.toppled) bad(`${kind} ${name}: toppled ${got.toppled}, baseline ${want.toppled}`);
      if (want.steps !== undefined) {
        if (got.steps === undefined) bad(`${kind} ${name}: no physics steps`);
        else if (Math.abs(got.steps - want.steps) > STEPS * want.steps) bad(`${kind} ${name}: physics steps ${got.steps}, baseline ${want.steps} (+/- ${STEPS * 100}%)`);
      }
      for (const k of TIMES) {
        if (want[k] === undefined || (base.machine || 'device') !== 'device') continue;
        if (got[k] === undefined) { bad(`${kind} ${name}: no ${k}`); continue; }
        const limit = want[k] * (1 + SLOWER) + SLACK;
        const line = `${kind} ${name}: ${k} ${got[k].toFixed(1)} ms, baseline ${want[k].toFixed(1)}`;
        if (got[k] > limit) bad(`${line} (limit ${limit.toFixed(1)})`);
        else if (got[k] < want[k] * (1 - SLOWER) - SLACK) out.push(`faster ${line}: move the baseline with --write`);
      }
    }
  }
  return { failed, lines: out };
}

function main(argv) {
  const args = [...argv];
  const flag = (name) => { const i = args.indexOf(name); if (i < 0) return undefined; const v = args[i + 1]; args.splice(i, 2); return v; };
  const write = args.includes('--write');
  if (write) args.splice(args.indexOf('--write'), 1);
  const basePath = flag('--baseline') || DEFAULT_BASELINE;
  const source = flag('--source');
  const [path] = args;
  if (!path) { console.error('usage: perf-compare.mjs <perf.json|perf.txt> [--baseline file] [--write [--source note]]'); return 2; }
  const run = load(path);
  if (!Object.keys(run.throws || {}).length) { console.error(`perf-compare: no throws in ${path}`); return 1; }
  const all = existsSync(basePath) ? JSON.parse(readFileSync(basePath, 'utf8')) : {};
  const machine = run.machine || 'device';
  if (write) {
    all[machine] = { ...run, source: source || path };
    writeFileSync(basePath, JSON.stringify(all, null, 2) + '\n');
    console.log(`perf-compare: ${basePath} ${machine} baseline is now build ${run.build} (engine ${run.engine})`);
    return 0;
  }
  const base = all[machine];
  if (!base) { console.error(`perf-compare: no ${machine} baseline in ${basePath} (make one with --write)`); return 1; }
  const { failed, lines } = compare(run, base);
  console.log(`perf-compare: ${machine} build ${run.build} (engine ${run.engine}) against build ${base.build} (engine ${base.engine})`);
  for (const l of lines) console.log('  ' + l);
  console.log(failed ? 'perf-compare: over budget' : 'perf-compare: within budget');
  return failed ? 1 : 0;
}

if (import.meta.url === `file://${process.argv[1]}`) process.exitCode = main(process.argv.slice(2));
