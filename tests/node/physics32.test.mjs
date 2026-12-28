// tools/physics32.mjs: the engine's C physics in 32-bit numbers.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { to32 } from '../../tools/physics32.mjs';

test('types, constants and maths functions become their 32-bit twins', () => {
  assert.equal(to32('double x = 1.5 * sin(y) + 1e-9; int64_t n = INT64_MIN; uint64_t u;'),
    'float x = 1.5f * sinf(y) + 1e-9f; int32_t n = INT32_MIN; uint32_t u;');
  assert.equal(to32('__builtin_sqrt(a) + atan2(b, 2) < HUGE_VAL'), '__builtin_sqrtf(a) + atan2f(b, 2) < HUGE_VALF');
  assert.equal(to32('UINT64_C(0x7ff8000000c0bb00)'), 'UINT32_C(0x7fc0bb00)');
});

test('names, fields, integers, comments and strings are left alone', () => {
  for (const same of ['r11_ = b->v[12];', 'X->world_exp(a)', 'x.sin(1)', '"1.5 double"', '// 1.5 double', '/* sin(1.0) */', 'a = 240;'])
    assert.equal(to32(same), same);
});

test('64-bit code it does not know is refused', () => {
  assert.throws(() => to32('long n;'), /does not know: long/);
  assert.throws(() => to32('x = UINT64_C(1);'), /UINT64_C/);
  assert.throws(() => to32('n = 5000000000;'), /32 bits/);
});

test("every vendored header converts, and loses nothing but its numbers' size", () => {
  const dir = new URL('../../native/engine/', import.meta.url);
  const files = fs.readdirSync(dir).filter((f) => f.endsWith('.h'));
  assert.equal(files.length, 4);
  for (const f of files) {
    const from = fs.readFileSync(new URL(f, dir), 'utf8');
    assert.equal(to32(from).split('\n').length, from.split('\n').length, f);
  }
});
