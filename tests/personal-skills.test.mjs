import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';

const script = fileURLToPath(new URL('../scripts/sync-personal-skills.mjs', import.meta.url));

test('sync follows the catalog and preserves unrelated installs', t => {
  const home = fs.mkdtempSync(path.join(os.tmpdir(), 'personal-skills-'));
  t.after(() => fs.rmSync(home, { recursive: true, force: true }));
  const repo = path.join(home, 'github/personal-skills');
  const shared = path.join(home, '.agents/skills');
  const claude = path.join(home, '.claude/skills');
  const source = path.join(repo, '.agents/skills');
  function sync(...names) {
    if (names.length) {
      const skills = names.map(name => ({ name, path: '.agents/skills/' + name }));
      fs.writeFileSync(path.join(repo, 'skills.json'), JSON.stringify({ schema_version: 1, skills }));
    }
    return spawnSync(process.execPath, [script], { env: { HOME: home }, encoding: 'utf8' });
  }

  assert.equal(sync().status, 0);
  assert(!fs.existsSync(shared));
  for (const name of ['first', 'second']) {
    fs.mkdirSync(path.join(source, name), { recursive: true });
    fs.writeFileSync(path.join(source, name, 'SKILL.md'), name);
  }
  fs.mkdirSync(path.join(shared, 'second'), { recursive: true });
  assert.equal(sync('first').status, 0);
  assert.equal(sync().stdout, '');
  assert.equal(sync('missing').status, 1);
  assert.equal(sync('../escape').status, 1);
  for (const dir of [shared, claude]) {
    assert.equal(fs.readlinkSync(path.join(dir, 'first')), path.join(source, 'first'));
  }
  fs.rmSync(path.join(source, 'first'), { recursive: true });
  const result = sync('second');
  assert.equal(result.status, 0);
  assert.match(result.stderr, /Preserving existing skill/);
  assert(fs.lstatSync(path.join(shared, 'second')).isDirectory());
  assert.equal(fs.readlinkSync(path.join(claude, 'second')), path.join(source, 'second'));
  for (const dir of [shared, claude]) assert(!fs.readdirSync(dir).includes('first'));
});

test('links created through a canonical checkout survive sync and retire with their entry', t => {
  const home = fs.mkdtempSync(path.join(os.tmpdir(), 'skills-alias-'));
  t.after(() => fs.rmSync(home, { recursive: true, force: true }));
  const repo = path.join(home, 'checkout');
  const shared = path.join(home, '.agents/skills');
  fs.mkdirSync(path.join(home, 'github'));
  fs.mkdirSync(shared, { recursive: true });
  fs.symlinkSync(repo, path.join(home, 'github/personal-skills'));
  const catalog = ['first', 'second'].map(name => ({ name, path: '.agents/skills/' + name }));
  for (const entry of catalog) {
    fs.mkdirSync(path.join(repo, entry.path), { recursive: true });
    fs.writeFileSync(path.join(repo, entry.path, 'SKILL.md'), entry.name);
  }
  const link = path.join(shared, 'first');
  fs.symlinkSync(fs.realpathSync(path.join(repo, catalog[0].path)), link);
  function sync(skills) {
    fs.writeFileSync(path.join(repo, 'skills.json'), JSON.stringify({ schema_version: 1, skills }));
    const result = spawnSync(process.execPath, [script], { env: { HOME: home }, encoding: 'utf8' });
    assert.equal(result.status, 0, result.stderr);
    assert.equal(result.stderr, '');
  }
  sync(catalog);
  assert(fs.existsSync(link));
  fs.rmSync(path.join(repo, catalog[0].path), { recursive: true });
  sync(catalog.slice(1));
  assert(!fs.lstatSync(link, { throwIfNoEntry: false }));
});
