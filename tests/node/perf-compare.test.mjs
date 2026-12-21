import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { compare, load, parseText, SLACK, SLOWER, STEPS } from '../../tools/perf-compare.mjs';

const TEXT = `perfbench 2026-12-01 10:00; version 1.0.0 (1.0.0); build 9; memory 100 KB
throws (5 each after one not counted; median [min-max]):
  cluster 5m toppled 2 [2-2]; rest 10.02 [9.93-10.19] s; live flight frames 151 [150-154] (calm tail 13 [13-13]); frame ms mean 59.0 [58.9-59.1] sd 7.3 [7.0-7.6] max 80.8 [78.8-81.2]
             update ms mean 30.3 [29.9-30.4] max 72.4 [71.7-74.6]; draw ms mean 27.1 [26.9-27.4] max 31.7 [31.2-32.2]; starved 22 [22-22] (not drawn 8 [8-8]); steps 345 [345-345] at 14.02 [13.92-14.08] ms; memory KB 2132 [2131-2133], max 2262 [2261-2263]
perfbench done

perfbench 2026-12-17 19:04; version 3.2.0 (3.2.0); build 29; memory 2246 KB
aim with the circle moving (plan solved every frame):
  kubb 1m  30 frames: update (replan) 24.60 ms (max 25.87), draw 12.0 ms (max 67.2)
throws (5 each after one not counted; median [min-max]):
  8m base    toppled 1 [1-1]; rest 4.04 [4.00-4.14] s; live flight frames 66 [65-66] (calm tail 7 [7-8]); frame ms mean 53.3 [53.0-53.6] sd 11.4 [11.1-11.6] max 70.8 [68.8-71.8]
             update ms mean 32.4 [32.1-32.7] max 47.5 [45.1-48.4]; draw ms mean 19.2 [19.1-19.3] max 23.3 [23.1-23.5]; starved 0 [0-0] (not drawn 0 [0-0]); steps 423 [423-423] at 5.57 [5.53-5.63] ms; memory KB 2138 [2137-2139], max 2243 [2242-2244]
perfbench done
`;

test('a perf.txt gives its last run, in perf.json shape', () => {
  const run = parseText(TEXT);
  assert.equal(run.build, 29);
  assert.equal(run.engine, '3.2.0');
  assert.deepEqual(Object.keys(run.throws), ['8m base']);
  assert.deepEqual(run.throws['8m base'], {
    toppled: 1, rest: 4.04, frames: 66, frameMean: 53.3, frameMax: 70.8,
    update: 32.4, draw: 19.2, starved: 0, steps: 423, memMax: 2243,
  });
  assert.deepEqual(run.aim, { 'kubb 1m': { update: 24.6, draw: 12 } });
});

test('the same run passes; a count that moves or a time past the limit fails', () => {
  const base = parseText(TEXT);
  assert.equal(compare(base, base).failed, false);
  const run = structuredClone(base);
  run.throws['8m base'].steps = Math.round(423 * (1 + STEPS)) + 1;
  run.throws['8m base'].toppled = 0;
  run.aim['kubb 1m'].update = 24.6 * (1 + SLOWER) + SLACK + 0.1;
  const { failed, lines } = compare(run, base);
  assert.equal(failed, true);
  assert.equal(lines.filter(l => l.startsWith('FAIL')).length, 3, lines.join('\n'));
});

test('faster passes with a note; a case missing from the run fails', () => {
  const base = parseText(TEXT);
  const run = structuredClone(base);
  run.throws['8m base'].draw = 10;
  let r = compare(run, base);
  assert.equal(r.failed, false);
  assert.match(r.lines.join(), /faster throw 8m base: draw/);
  delete run.throws['8m base'];
  r = compare(run, base);
  assert.equal(r.failed, true);
  assert.match(r.lines.join(), /8m base: not in the run/);
});

test('the committed baseline loads and its device run is the telemetry file it names', () => {
  const all = JSON.parse(readFileSync(new URL('../../telemetry/perf-baseline.json', import.meta.url), 'utf8'));
  assert.ok(all.device, 'a device baseline');
  const file = all.device.source.split(' ')[0];
  const run = load(new URL('../../' + file, import.meta.url).pathname);
  assert.equal(compare(run, all.device).failed, false);
  assert.equal(Object.keys(all.device.throws).length, 5);
});

test('the Simulator baseline holds counts only: its times never fail a run', () => {
  const all = JSON.parse(readFileSync(new URL('../../telemetry/perf-baseline.json', import.meta.url), 'utf8'));
  assert.equal(all.simulator.machine, 'simulator');
  const run = structuredClone(all.simulator);
  for (const t of Object.values(run.throws)) t.frameMean *= 10;
  assert.equal(compare(run, all.simulator).failed, false);
  run.throws['cluster 5m'].steps += 100;
  assert.equal(compare(run, all.simulator).failed, true);
});
