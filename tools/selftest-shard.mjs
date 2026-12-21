// Splits the Simulator scenarios into shards of about equal time, for CI's runners.
//
//   node tools/selftest-shard.mjs <index> <count> <scenario>...
//     prints shard <index> (1-based) of <count>: its scenarios, space separated.
//
// Times come from tools/selftest-times.json (seconds a scenario took in one `make
// selftest` on a Mac); a scenario not listed there counts as the slowest listed one, so
// a new scenario never makes a shard short by surprise. Longest first, each to the
// shard with the least time so far (ties to the lower shard): every shard gets the same
// answer from the same list, so together they run each scenario exactly once.
import { readFileSync } from 'node:fs';

export function shards(scenarios, times, count) {
  const fallback = Math.max(1, ...Object.values(times));
  const cost = s => times[s] ?? fallback;
  const sorted = [...new Set(scenarios)].sort((a, b) => cost(b) - cost(a) || (a < b ? -1 : 1));
  const out = Array.from({ length: count }, () => ({ seconds: 0, scenarios: [] }));
  for (const s of sorted) {
    let best = out[0];
    for (const shard of out) if (shard.seconds < best.seconds) best = shard;
    best.scenarios.push(s);
    best.seconds += cost(s);
  }
  for (const shard of out) shard.scenarios.sort();
  return out;
}

function main(argv) {
  const [index, count, ...scenarios] = argv;
  const i = Number(index), n = Number(count);
  if (!Number.isInteger(i) || !Number.isInteger(n) || i < 1 || i > n || !scenarios.length) {
    console.error('usage: selftest-shard.mjs <index> <count> <scenario>...');
    return 2;
  }
  const times = JSON.parse(readFileSync(new URL('./selftest-times.json', import.meta.url), 'utf8'));
  const shard = shards(scenarios, times, n)[i - 1];
  if (!shard.scenarios.length) {
    console.error(`shard ${i} of ${n} is empty: fewer scenarios than shards`);
    return 1;
  }
  console.log(shard.scenarios.join(' '));
  return 0;
}

if (import.meta.url === `file://${process.argv[1]}`) process.exitCode = main(process.argv.slice(2));
