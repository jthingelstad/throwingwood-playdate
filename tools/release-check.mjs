// The release guards `make release` runs (docs/AGENT-REFERENCE.md "Commands").
//
//   node tools/release-check.mjs before
//     Refuses unless source/pdxinfo's buildNumber is above the build of the last release
//     tag (v*, newest by version), and no tag v<version> exists yet: a Playdate keeps the
//     higher build, so a ZIP whose build equals a published one would not install over it.
//   node tools/release-check.mjs after <zip>
//     Prints the ZIP's size and SHA-256 and the tag to create on this commit (it creates
//     nothing: tagging and publishing are the owner's steps).
import { createHash } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { readFileSync, statSync } from 'node:fs';

export function parsePdxinfo(text) {
  const info = {};
  for (const line of text.split('\n')) {
    const m = line.match(/^(\w+)=(.*)$/);
    if (m) info[m[1]] = m[2].trim();
  }
  return { version: info.version, build: Number(info.buildNumber) };
}

// Problems with releasing `next` ({version, build}) after the tags [{name, version, build}],
// newest first.
export function problems(next, tags) {
  const found = [];
  if (!/^\d+\.\d+\.\d+$/.test(next.version || '')) found.push(`pdxinfo version "${next.version}" is not x.y.z`);
  if (!Number.isInteger(next.build) || next.build < 1) found.push(`pdxinfo buildNumber "${next.build}" is not a whole number`);
  const last = tags[0];
  if (last && Number.isInteger(next.build) && next.build <= last.build) {
    found.push(`buildNumber ${next.build} is not above ${last.name}'s ${last.build}: raise buildNumber (and version) in source/pdxinfo`);
  }
  const same = tags.find(t => t.name === 'v' + next.version);
  if (same) found.push(`tag ${same.name} already exists (build ${same.build}): raise version in source/pdxinfo`);
  return found;
}

function git(...args) {
  return execFileSync('git', args, { encoding: 'utf8' }).trim();
}

export function releaseTags() {
  const names = git('tag', '--list', 'v*', '--sort=-v:refname').split('\n').filter(n => /^v\d+\.\d+\.\d+$/.test(n));
  return names.map(name => ({ name, ...parsePdxinfo(git('show', `${name}:source/pdxinfo`)) }));
}

export function digest(path) {
  return { bytes: statSync(path).size, sha256: createHash('sha256').update(readFileSync(path)).digest('hex') };
}

function main([mode, zip]) {
  const next = parsePdxinfo(readFileSync('source/pdxinfo', 'utf8'));
  if (mode === 'before') {
    const tags = releaseTags();
    const found = problems(next, tags);
    if (found.length) {
      for (const p of found) console.error('release: ' + p);
      return 1;
    }
    console.log(`release: ${next.version} build ${next.build}, after ${tags[0] ? `${tags[0].name} build ${tags[0].build}` : 'no release tag'}`);
    return 0;
  }
  if (mode === 'after' && zip) {
    const { bytes, sha256 } = digest(zip);
    const head = git('rev-parse', 'HEAD');
    const dirty = git('status', '--porcelain', '--', 'source') !== '';
    console.log(`release: ${zip}`);
    console.log(`  size    ${bytes} bytes (${(bytes / 1048576).toFixed(2)} MB)`);
    console.log(`  sha256  ${sha256}`);
    console.log(`  tag     v${next.version} on ${head.slice(0, 12)} (build ${next.build}), once it is published:`);
    console.log(`          git tag -a v${next.version} ${head} -m "${next.version} (build ${next.build})" && git push origin v${next.version}`);
    if (dirty) console.log('  WARNING source/ has uncommitted changes: this ZIP is not that commit');
    return 0;
  }
  console.error('usage: release-check.mjs before | after <zip>');
  return 2;
}

if (import.meta.url === `file://${process.argv[1]}`) process.exitCode = main(process.argv.slice(2));
