import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { test } from 'node:test';
import { shards } from '../../tools/selftest-shard.mjs';

test('every scenario lands in exactly one shard, longest first to the least loaded', () => {
  const times = { a: 30, b: 20, c: 10, d: 10, e: 5 };
  const out = shards(['e', 'd', 'c', 'b', 'a'], times, 2);
  assert.deepEqual(out.map(s => s.scenarios), [['a', 'd'], ['b', 'c', 'e']]);
  assert.deepEqual(out.map(s => s.seconds), [40, 35]);
});

test('a scenario with no recorded time counts as the slowest one', () => {
  const out = shards(['a', 'new'], { a: 30 }, 2);
  assert.deepEqual(out.map(s => s.seconds), [30, 30]);
});

test("today's scenarios all have a time and split into shards that cover them once", () => {
  const scenarios = readdirSync(new URL('../../source/selftest/', import.meta.url))
    .filter(f => f.endsWith('.lua') && f !== 'runner.lua' && !f.startsWith('_'))
    .map(f => f.slice(0, -4));
  const times = JSON.parse(readFileSync(new URL('../../tools/selftest-times.json', import.meta.url), 'utf8'));
  const missing = scenarios.filter(s => !(s in times));
  assert.deepEqual(missing, [], 'add these to tools/selftest-times.json');
  for (const n of [1, 4, 8, 12]) {
    const all = shards(scenarios, times, n).flatMap(s => s.scenarios).sort();
    assert.deepEqual(all, [...scenarios].sort());
  }
});
