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
