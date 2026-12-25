// tools/lint.mjs's own reading of a source. What the checker finds is held by the
// planted mistakes each `make lint` must report (tests/fixtures/lint/planted.lua).
import test from 'node:test';
import assert from 'node:assert/strict';
import { calledPath, codeOnly, consoleNames, fieldsSet, modulePath, readsSetting, resolver, unknownMethods } from '../../tools/lint.mjs';

const pathOf = (src, field) => modulePath(src, src.lastIndexOf(`.${field}`) + 1, resolver(src, 'tw'));

test('comments and strings are blanked, line by line', () => {
  const src = 'a = "x:y()" -- b:c()\n--[[ d:e()\nf ]] g = [[h:i()]] .. \'j\\\'k:l()\'';
  const out = codeOnly(src);
  assert.equal(out.length, src.length);
  assert.equal(out.split('\n').length, 3);
  assert.doesNotMatch(out, /:/);
  assert.match(out, /g = /);
});

test('a local names a module when set to a plain path, also through another local', () => {
  assert.equal(pathOf('x = tw.plan.solve', 'solve'), 'tw.plan.solve');
  assert.equal(pathOf('local w, plan <const> = tw.world, tw.plan\nplan.solve()', 'solve'), 'tw.plan.solve');
  assert.equal(pathOf('local plan = tw.plan\nlocal t = plan.tune\nx = t.aim', 'aim'), 'tw.plan.tune.aim');
  assert.equal(pathOf('local w = tw.world.new {}\nw.step()', 'step'), null);
  assert.equal(pathOf('local plan = tw.plan\ns.plan.solve()', 'solve'), null);
});

test('a name reused inside a block is the module again after it', () => {
  const after = (block) => pathOf(`local plan = tw.plan\n${block}\nplan.solve()`, 'solve');
  for (const block of ['function f(plan) return plan.a end', 'local f = function(plan)\nif plan then g() end\nend',
    'for _, plan in ipairs(l) do g(plan.a) end', 'while x do local plan = {} g(plan.a) end', 'do local plan = 1 end',
    'if x then local plan = {} elseif y then g() else local plan = 2 end', 'repeat local plan = {} until x',
    'for i = 1, 2 do for _, plan in ipairs(l) do g() end end']) assert.equal(after(block), 'tw.plan.solve', block);
  assert.equal(after('local plan = {}'), null);
  assert.equal(pathOf('local plan = tw.plan\nif x then local plan = {} return plan.solve end', 'solve'), null);
  assert.equal(pathOf('local plan = tw.plan\nif x then g() else local plan = {}\nplan.solve() end', 'solve'), null);
});

test('a repeat block\'s locals reach to the end of its until condition', () => {
  assert.equal(pathOf('repeat\nlocal plan = tw.plan\nuntil plan.solve()', 'solve'), 'tw.plan.solve');
  assert.equal(pathOf('local plan = tw.plan\nrepeat\nlocal plan = {}\nuntil plan.solve()\n', 'solve'), null);
  assert.equal(pathOf('local plan = tw.plan\nrepeat\nlocal plan = {}\nuntil f(1,\n2)\nor plan.solve()\n', 'solve'), null);
  assert.equal(pathOf('local plan = tw.plan\nrepeat\nlocal plan = {}\nuntil f(1,\n2)\nplan.solve()', 'solve'), 'tw.plan.solve');
});

test('a name declared again is no longer the module', () => {
  assert.equal(pathOf('local t = tw.plan.tune\nfunction f(t) return t.aim end', 'aim'), null);
  assert.equal(pathOf('local t = tw.plan.tune\nfor _, t in ipairs(l) do t.aim() end', 'aim'), null);
  assert.equal(pathOf('local t = tw.plan.tune\nlocal t = {}\nt.aim = 1', 'aim'), null);
});

test('an argument belongs to the call around it', () => {
  const src = 'local plan = tw.plan\nplan.arc(f(1), { 2 }, extra)\nfile.rename(a, b)';
  const resolve = resolver(src, 'tw');
  assert.equal(calledPath(src, src.indexOf('extra'), resolve), 'tw.plan.arc');
  assert.equal(calledPath(src, src.indexOf('b)'), resolve), null);
});

test('a function given to a module is a hook, another value is not', () => {
  const src = 'local throw = tw.scenes.throw\nthrow.done = function() end\nthrow.level = 2\nif throw.go == 1 then end\ns.x = 1';
  assert.deepEqual(fieldsSet(src, resolver(src, 'tw')), ['throw.done']);
});

test('a console name is read whole, with its line', () => {
  assert.deepEqual(consoleNames('local gfx <const> = playdate.graphics\ngfx.font.new("a")\n-- gfx.nope()\ns.gfx.no()'),
    [{ line: 1, name: 'playdate.graphics' }, { line: 2, name: 'playdate.graphics.font.new' }]);
});

test('a method neither the game nor the SDK defines is found with its line', () => {
  const found = unknownMethods({
    'a.lua': 'function A:go() end\nA.stop = go\nlocal t = { rest = 1 }',
    'b.lua': 'a:go()\na:stop()\na:rest()\n("x"):format(1)\n-- a:nope()\na:og()\nfont:getHeight()',
  }, ['getHeight']);
  assert.deepEqual(found, [{ file: 'b.lua', line: 6, name: 'og' }]);
});

test('a setting is known when its own module reads it, not when only written or read elsewhere', () => {
  const sources = { 'core/drill.lua': 'x = t.map\nt.wrote = 1\n-- t.said', 'core/plan.lua': 'x = t.other' };
  const known = (name) => readsSetting(sources, `tw.drill.tune.${name}`);
  assert.deepEqual(['map', 'wrote', 'said', 'other'].map(known), [true, false, false, false]);
});
