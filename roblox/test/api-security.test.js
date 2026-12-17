'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { execFileSync } = require('node:child_process');
const path = require('node:path');
const { buildRestrictions, loadRestrictions, scanLuau } = require('../src/api-security');

const restrictions = loadRestrictions();

test('flags the write that broke Comet Catchers v10-12', () => {
  const found = scanLuau('\tworkspace.FallenPartsDestroyHeight = -120\n', restrictions);
  assert.equal(found.length, 1);
  assert.equal(found[0].name, 'FallenPartsDestroyHeight');
  assert.match(found[0].level, /PluginSecurity/);
});

test('flags non-creatable classes, ignores comparisons, comments and common names', () => {
  assert.equal(scanLuau('local p = Instance.new("Workspace")', restrictions).length, 1);
  assert.deepEqual(scanLuau('if workspace.FallenPartsDestroyHeight == -120 then end', restrictions), []);
  assert.deepEqual(scanLuau('-- workspace.FallenPartsDestroyHeight = -120', restrictions), []);
  assert.deepEqual(scanLuau('part.Size = v; label.Text = "x"; f.Name = "y"; conn:Disconnect()', restrictions), []);
});

test('the real v10 world build is caught (regression from git history)', () => {
  const root = path.join(__dirname, '..', '..');
  let source;
  try {
    source = execFileSync('git', ['show', '54f38b7:roblox/games/comet-catchers/src/server/WorldService.luau'], { cwd: root, encoding: 'utf8' });
  } catch {
    return; // shallow CI clone without that commit; the unit case above still pins it
  }
  const names = scanLuau(source, restrictions).map((f) => f.name);
  assert.ok(names.includes('FallenPartsDestroyHeight'));
});

test('only names restricted on every declaring class count', () => {
  const dump = {
    Classes: [
      { Name: 'A', Members: [{ MemberType: 'Property', Name: 'Secret', Security: { Read: 'None', Write: 'PluginSecurity' } }, { MemberType: 'Property', Name: 'Size', Security: { Read: 'None', Write: 'PluginSecurity' } }] },
      { Name: 'B', Tags: ['NotCreatable'], Members: [{ MemberType: 'Property', Name: 'Size', Security: { Read: 'None', Write: 'None' } }, { MemberType: 'Function', Name: 'Disconnect', Security: 'PluginSecurity' }] },
    ],
  };
  const r = buildRestrictions(dump);
  assert.deepEqual(Object.keys(r.properties), ['Secret']);
  assert.deepEqual(r.methods, {});
  assert.deepEqual(r.notCreatable, ['B']);
});
