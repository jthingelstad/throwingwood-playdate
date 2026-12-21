import assert from 'node:assert/strict';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';
import { digest, parsePdxinfo, problems } from '../../tools/release-check.mjs';

const TAGS = [{ name: 'v3.2.0', version: '3.2.0', build: 31 }, { name: 'v1.1.1', version: '1.1.1', build: 19 }];

test('pdxinfo gives its version and build number', () => {
  assert.deepEqual(parsePdxinfo('name=Kubb\nversion=3.3.0\nbuildNumber=32\n'), { version: '3.3.0', build: 32 });
});

test('a build above the last tag with a new version may be released', () => {
  assert.deepEqual(problems({ version: '3.3.0', build: 32 }, TAGS), []);
  assert.deepEqual(problems({ version: '1.0.0', build: 1 }, []), []);
});

test('the build the last release has, or a lower one, is refused (main today: 3.2.0 build 31)', () => {
  const same = problems({ version: '3.2.0', build: 31 }, TAGS).join('\n');
  assert.match(same, /buildNumber 31 is not above v3.2.0's 31/);
  assert.match(same, /tag v3.2.0 already exists/);
  assert.match(problems({ version: '3.3.0', build: 30 }, TAGS).join(), /not above v3.2.0's 31/);
});

test('a raised build on a version already tagged is refused', () => {
  assert.deepEqual(problems({ version: '3.2.0', build: 32 }, TAGS), ['tag v3.2.0 already exists (build 31): raise version in source/pdxinfo']);
});

test('a malformed version or build is refused', () => {
  assert.equal(problems({ version: '3.3', build: NaN }, TAGS).length, 2);
});

test('the digest is the size and SHA-256 of the bytes', t => {
  const dir = mkdtempSync(join(tmpdir(), 'release-'));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const zip = join(dir, 'a.zip');
  writeFileSync(zip, 'abc');
  assert.deepEqual(digest(zip), { bytes: 3, sha256: 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad' });
});
