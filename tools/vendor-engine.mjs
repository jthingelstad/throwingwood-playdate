// source/core is the Kubb Engine's core/ (jthingelstad/kubb-engine) at a tagged
// release, copied byte for byte, and source/engine/version.lua is the engine's
// version.lua at the same tag (tw.engine.version: the version the title shows
// beside the game's, device/version). native/engine is the engine's physics in C at that
// tag, the headers a client compiles (docs/notes/native.md). source/modes/<id> is the
// engine's modes/<id> for each game mode the Playdate plays (MODES below), and no other.
// Never edit any of them: fix behaviour in the engine, tag a release there, then sync here.
//
//   node tools/vendor-engine.mjs sync [vX.Y.Z]   copy core/ and version.lua at the tag
//                                                (default: the tag in engine-core.json)
//                                                and write engine-core.json
//   node tools/vendor-engine.mjs check           fail if source/core or
//                                                source/engine/version.lua differs
//                                                from engine-core.json
//   node tools/vendor-engine.mjs check --tag     the same, and fail unless an engine
//                                                checkout is present to check it
//                                                against the tag (CI fetches the tag)
//
// The engine is read from a checkout through git, at the tag and never from its
// working tree: $KUBB_ENGINE, else ../kubb-engine beside this repository. sync
// refuses a tag whose files disagree with that tag's engine.json. check always
// compares source/core with engine-core.json (the file list and a sha256 per
// file), and when an engine checkout is present it also compares engine-core.json
// with the tag's engine.json and commit and the tag's own core/ and version.lua
// bytes; without one it says so and passes on the first part alone, unless given
// --tag (CI fetches the manifest's tag from the public repository and passes it).
import { createHash } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const dest = path.join(root, 'source', 'core');
const manifestPath = path.join(root, 'engine-core.json');
const PREFIX = 'core/';
// the engine's version.lua, vendored beside the core
const VERSION_FILE = 'version.lua';
const versionDest = path.join(root, 'source', 'engine', VERSION_FILE);
// the engine's physics in C: these headers, made from core/ (kubb-engine's tools/native)
const NATIVE = ['phys_base.h', 'phys_gen.h', 'phys_hand.h', 'phys_view.h'].map((f) => `native/${f}`);
const nativeDest = path.join(root, 'native', 'engine');
// the game modes the Playdate plays: the engine's modes/<id>/, each whole. A mode's folder
// imports only the core and itself, so the engine's modes/list.lua (every mode) stays there.
const MODES = ['baseball'];
const MODE_PREFIX = 'modes/';
const isMode = (f) => MODES.some((id) => f.startsWith(`${MODE_PREFIX}${id}/`));
const modesDest = path.join(root, 'source', 'modes');

const sha = (buf) => createHash('sha256').update(buf).digest('hex');
const fail = (msg) => {
  console.error(msg);
  process.exit(1);
};

function engineDir() {
  const dir = path.resolve(process.env.KUBB_ENGINE || path.join(root, '..', 'kubb-engine'));
  return fs.existsSync(path.join(dir, '.git')) ? dir : null;
}

const git = (dir, args, opts = {}) =>
  execFileSync('git', ['-C', dir, ...args], { maxBuffer: 64 << 20, ...opts });

// The tag's commit, its engine.json, its core/ files and C headers ({ 'core/x.lua': Buffer }),
// and its version.lua (a Buffer).
function readTag(dir, tag) {
  let commit;
  try {
    commit = git(dir, ['rev-parse', '--verify', '--quiet', `refs/tags/${tag}^{commit}`], {
      encoding: 'utf8',
      stdio: ['ignore', 'pipe', 'ignore'],
    }).trim();
  } catch {
    fail(`kubb-engine at ${dir} has no tag ${tag} (git fetch --tags there)`);
  }
  const engine = JSON.parse(git(dir, ['show', `${commit}:engine.json`], { encoding: 'utf8' }));
  const names = git(dir, ['ls-tree', '-r', '--name-only', commit, '--', 'core', ...MODES.map((id) => MODE_PREFIX + id)], { encoding: 'utf8' })
    .split('\n')
    .filter(Boolean)
    .sort()
    .concat(NATIVE);
  const files = {};
  for (const n of names) files[n] = git(dir, ['show', `${commit}:${n}`]);
  let version = null;
  try {
    version = git(dir, ['show', `${commit}:${VERSION_FILE}`], { stdio: ['ignore', 'pipe', 'ignore'] });
  } catch {
    // a tag from before the engine had a version.lua
  }
  return { commit, engine, files, version };
}

// What engine.json says core/ and version.lua hold, keyed by path.
const engineCore = (engine) =>
  Object.fromEntries(
    Object.entries({ ...engine.files, ...engine.native })
      .filter(([f]) => f.startsWith(PREFIX) || isMode(f) || f === VERSION_FILE || NATIVE.includes(f))
      .sort(([a], [b]) => (a < b ? -1 : 1)),
  );

// Differences between two { path: sha256 } maps, as lines.
function compare(have, want, haveName, wantName) {
  const bad = [];
  for (const f of Object.keys(want)) {
    if (!(f in have)) bad.push(`${f} is in ${wantName} but not in ${haveName}`);
    else if (have[f] !== want[f]) bad.push(`${f} differs from ${wantName}`);
  }
  for (const f of Object.keys(have)) if (!(f in want)) bad.push(`${f} is in ${haveName} but not in ${wantName}`);
  return bad;
}

function vendored() {
  const out = {};
  for (const f of fs.readdirSync(dest).sort()) {
    const p = path.join(dest, f);
    if (fs.statSync(p).isDirectory()) out[`${PREFIX}${f}/`] = 'a directory';
    else out[PREFIX + f] = sha(fs.readFileSync(p));
  }
  for (const f of fs.existsSync(nativeDest) ? fs.readdirSync(nativeDest).sort() : [])
    out[`native/${f}`] = sha(fs.readFileSync(path.join(nativeDest, f)));
  for (const f of fs.existsSync(modesDest) ? fs.readdirSync(modesDest, { recursive: true }).sort() : []) {
    const p = path.join(modesDest, f);
    if (fs.statSync(p).isFile()) out[MODE_PREFIX + f.split(path.sep).join('/')] = sha(fs.readFileSync(p));
  }
  if (fs.existsSync(versionDest)) out[VERSION_FILE] = sha(fs.readFileSync(versionDest));
  return out;
}

const readManifest = () => JSON.parse(fs.readFileSync(manifestPath, 'utf8'));

const mode = process.argv[2];
if (mode === 'sync') {
  const dir = engineDir();
  if (!dir) fail('no kubb-engine checkout: set KUBB_ENGINE or clone it beside this repository');
  const tag = process.argv[3] || readManifest().tag;
  if (!/^v\d+\.\d+\.\d+$/.test(tag || '')) fail(`${tag} is not a release tag (vX.Y.Z)`);
  const { commit, engine, files, version } = readTag(dir, tag);
  if (`v${engine.version}` !== tag) fail(`${tag}'s engine.json says version ${engine.version}`);
  if (!version) fail(`${tag} has no ${VERSION_FILE}: the title shows the engine's version from it`);
  const hashes = Object.fromEntries(Object.entries(files).map(([f, b]) => [f, sha(b)]));
  hashes[VERSION_FILE] = sha(version);
  const bad = compare(hashes, engineCore(engine), `${tag}'s core/`, `${tag}'s engine.json`);
  if (Object.keys(hashes).some((f) => f.startsWith(PREFIX) && f.slice(PREFIX.length).includes('/')))
    bad.push(`${tag}'s core/ has a subfolder; this script copies a flat core/`);
  for (const id of MODES)
    if (!files[`${MODE_PREFIX}${id}/mode.lua`]) bad.push(`${tag} has no ${MODE_PREFIX}${id}/mode.lua`);
  if (bad.length) fail(`refusing ${tag}:\n  ` + bad.join('\n  '));
  fs.rmSync(dest, { recursive: true, force: true });
  fs.mkdirSync(dest, { recursive: true });
  fs.rmSync(nativeDest, { recursive: true, force: true });
  fs.mkdirSync(nativeDest, { recursive: true });
  fs.rmSync(modesDest, { recursive: true, force: true });
  for (const [f, b] of Object.entries(files)) {
    let to = path.join(nativeDest, path.basename(f));
    if (f.startsWith(PREFIX)) to = path.join(dest, f.slice(PREFIX.length));
    else if (isMode(f)) to = path.join(modesDest, f.slice(MODE_PREFIX.length));
    fs.mkdirSync(path.dirname(to), { recursive: true });
    fs.writeFileSync(to, b);
  }
  fs.mkdirSync(path.dirname(versionDest), { recursive: true });
  fs.writeFileSync(versionDest, version);
  const manifest = {
    source: 'jthingelstad/kubb-engine core/, native/ and modes/',
    tag,
    version: engine.version,
    commit,
    files: hashes,
  };
  fs.writeFileSync(manifestPath, JSON.stringify(manifest, null, 2) + '\n');
  console.log(`vendored kubb-engine ${tag} (${commit.slice(0, 7)}): ${Object.keys(files).length} files in source/core, source/modes and native/engine, and source/engine/${VERSION_FILE}`);
} else if (mode === 'check') {
  const m = readManifest();
  const bad = compare(vendored(), m.files || {}, 'the vendored copy', 'engine-core.json');
  if (bad.length) fail('source/core, source/modes, source/engine or native/engine does not match engine-core.json (never edit them; make vendor-sync):\n  ' + bad.join('\n  '));
  const dir = engineDir();
  if (!dir && process.argv.includes('--tag'))
    fail(`check --tag: no kubb-engine checkout to read ${m.tag} from (set KUBB_ENGINE)`);
  if (!dir) {
    console.log(`source/core, source/modes, source/engine and native/engine match engine-core.json (kubb-engine ${m.tag}, ${Object.keys(m.files).length} files); no kubb-engine checkout, so not checked against the tag`);
  } else {
    const { commit, engine, files, version } = readTag(dir, m.tag);
    const more = compare(m.files, engineCore(engine), 'engine-core.json', `${m.tag}'s engine.json`);
    // and the tag's own bytes, so a manifest edited with the core cannot pass
    const tagged = Object.fromEntries(Object.entries(files).map(([f, b]) => [f, sha(b)]));
    if (version) tagged[VERSION_FILE] = sha(version);
    more.push(...compare(m.files, tagged, 'engine-core.json', `${m.tag}'s files`));
    if (commit !== m.commit) more.push(`${m.tag} is ${commit.slice(0, 7)} in kubb-engine, engine-core.json says ${m.commit.slice(0, 7)}`);
    if (engine.version !== m.version) more.push(`${m.tag}'s engine.json says version ${engine.version}, engine-core.json ${m.version}`);
    if (more.length) fail('engine-core.json does not match kubb-engine:\n  ' + more.join('\n  '));
    console.log(`source/core, source/modes, source/engine and native/engine match kubb-engine ${m.tag} (${m.commit.slice(0, 7)}, ${Object.keys(m.files).length} files)`);
  }
} else {
  console.error('usage: node tools/vendor-engine.mjs sync [vX.Y.Z] | check');
  process.exit(2);
}
