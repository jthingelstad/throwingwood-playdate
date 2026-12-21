// The proof that the Simulator self-tests ran on this commit.
//
//   node tools/selftest-proof.mjs record <out> <rev> <pass|fail> <seconds> <scenario>...
//     `make selftest` writes <out>/result.json at the end of every run. <rev> is the
//     commit the run built, or empty when source/, tools/, tests/ or the Makefile had
//     uncommitted changes at its start or end (such a run proves no commit).
//   node tools/selftest-proof.mjs check <out> <scenario>...
//     `make selftest-check` fails unless the last run passed, ran on HEAD with a clean
//     tree and covered exactly today's scenarios. It prints one line for the pull request.
import { execFileSync } from 'node:child_process';
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

export const TRACKED = ['source', 'tools', 'Makefile', 'tests'];

function git(...args) {
  return execFileSync('git', args, { encoding: 'utf8' }).trim();
}

export function record(out, rev, result, seconds, scenarios) {
  if (result !== 'pass' && result !== 'fail') throw new Error(`result must be pass or fail, not ${result}`);
  const proof = {
    commit: rev || null,
    result,
    scenarios: [...scenarios].sort(),
    seconds: Number(seconds),
    finished: new Date().toISOString(),
  };
  writeFileSync(join(out, 'result.json'), JSON.stringify(proof, null, 2) + '\n');
  return proof;
}

// Returns the problems with a proof against a commit, a dirty flag and today's scenarios.
export function problems(proof, head, dirty, scenarios) {
  if (!proof) return ['no self-test run recorded (run `make selftest`)'];
  const found = [];
  if (proof.result !== 'pass') found.push('the last self-test run failed');
  if (!proof.commit) found.push('the last run had uncommitted changes, so it proves no commit');
  else if (proof.commit !== head) found.push(`the last run was on ${proof.commit.slice(0, 12)}, HEAD is ${head.slice(0, 12)}`);
  if (dirty) found.push('source/, tools/, tests/ or the Makefile has uncommitted changes since');
  const want = new Set(scenarios);
  const got = new Set(proof.scenarios || []);
  const missing = [...want].filter(s => !got.has(s));
  const extra = [...got].filter(s => !want.has(s));
  if (missing.length) found.push(`not run: ${missing.join(', ')}`);
  if (extra.length) found.push(`run but no longer a scenario: ${extra.join(', ')}`);
  return found;
}

function main(argv) {
  const [mode, out, ...rest] = argv;
  if (mode === 'record') {
    const [rev, result, seconds, ...scenarios] = rest;
    record(out, rev, result, seconds, scenarios);
    return 0;
  }
  if (mode === 'check') {
    const path = join(out, 'result.json');
    const proof = existsSync(path) ? JSON.parse(readFileSync(path, 'utf8')) : null;
    const head = git('rev-parse', 'HEAD');
    const dirty = git('status', '--porcelain', '--', ...TRACKED) !== '';
    const found = problems(proof, head, dirty, rest);
    if (found.length) {
      for (const p of found) console.error('selftest-check: ' + p);
      return 1;
    }
    const minutes = Math.round(proof.seconds / 6) / 10;
    console.log(`selftest-check: ${proof.scenarios.length} Simulator scenarios passed on ${head.slice(0, 12)} (${minutes} min, ${proof.finished})`);
    return 0;
  }
  console.error('usage: selftest-proof.mjs record|check <out> ...');
  return 2;
}

if (import.meta.url === `file://${process.argv[1]}`) process.exitCode = main(process.argv.slice(2));
