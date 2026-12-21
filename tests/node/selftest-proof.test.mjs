import assert from 'node:assert/strict';
import { mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';
import { problems, record } from '../../tools/selftest-proof.mjs';

const HEAD = 'a'.repeat(40);
const ALL = ['hello', 'title'];

function proof(t, rev, result, scenarios = ALL) {
  const dir = mkdtempSync(join(tmpdir(), 'playdate-proof-'));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  record(dir, rev, result, '612', scenarios);
  return JSON.parse(readFileSync(join(dir, 'result.json'), 'utf8'));
}

test('a passing run on HEAD with every scenario and a clean tree is proof', t => {
  const p = proof(t, HEAD, 'pass', ['title', 'hello']);
  assert.deepEqual(p.scenarios, ALL);
  assert.equal(p.seconds, 612);
  assert.deepEqual(problems(p, HEAD, false, ALL), []);
});

test('no run, a failed run or a run on uncommitted changes is no proof', t => {
  assert.match(problems(null, HEAD, false, ALL)[0], /no self-test run recorded/);
  assert.match(problems(proof(t, HEAD, 'fail'), HEAD, false, ALL).join(), /failed/);
  assert.match(problems(proof(t, '', 'pass'), HEAD, false, ALL).join(), /uncommitted changes, so it proves no commit/);
});

test('a run on another commit, or edits since, is no proof for HEAD', t => {
  const p = proof(t, 'b'.repeat(40), 'pass');
  assert.match(problems(p, HEAD, false, ALL).join(), /was on bbbbbbbbbbbb, HEAD is aaaaaaaaaaaa/);
  assert.match(problems(proof(t, HEAD, 'pass'), HEAD, true, ALL).join(), /uncommitted changes since/);
});

test('a scenario added or removed since the run is named', t => {
  const p = proof(t, HEAD, 'pass', ['hello', 'old']);
  const found = problems(p, HEAD, false, ALL).join('\n');
  assert.match(found, /not run: title/);
  assert.match(found, /no longer a scenario: old/);
});

test('record refuses a result that is neither pass nor fail', t => {
  assert.throws(() => proof(t, HEAD, 'ok'), /pass or fail/);
});

test('shards merge into one proof: same commit, each scenario once, the slowest shard\'s time', async () => {
  const { merge } = await import('../../tools/selftest-proof.mjs');
  const part = (scenarios, seconds, extra = {}) =>
    ({ commit: HEAD, result: 'pass', scenarios, seconds, finished: '2026-12-21T00:00:0' + seconds % 10 + 'Z', ...extra });
  const { proof, found } = merge([part(['title'], 61), part(['hello'], 75)]);
  assert.deepEqual(found, []);
  assert.deepEqual(proof.scenarios, ALL);
  assert.equal(proof.seconds, 75);
  assert.equal(proof.shards, 2);
  assert.deepEqual(problems(proof, HEAD, false, ALL), []);
  const failed = merge([part(['title'], 1), part(['hello'], 2, { result: 'fail' })]);
  assert.match(failed.found.join(), /a shard failed \(hello\)/);
  assert.match(problems(failed.proof, HEAD, false, ALL).join(), /failed/);
  assert.match(merge([part(['title'], 1), part(['hello'], 2, { commit: 'b'.repeat(40) })]).found.join(), /different commits/);
  assert.match(merge([part(['title'], 1), part(['title', 'hello'], 2)]).found.join(), /ran twice: title/);
  assert.match(merge([]).found.join(), /no shard results/);
  assert.match(problems(merge([part(['title'], 1)]).proof, HEAD, false, ALL).join(), /not run: hello/);
});
