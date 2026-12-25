import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const home = os.homedir();
const repo = path.join(home, 'github/personal-skills');
const source = path.join(repo, '.agents/skills');
const catalog = path.join(repo, 'skills.json');
const validName = /^[a-z0-9]+(?:-[a-z0-9]+)*$/;

if (!fs.existsSync(repo)) process.exit(0);

// Node resolves the creator's module path through aliases such as /var and /private/var.
const canonicalSource = fs.realpathSync(source);
function isManaged(link, name) {
  const target = fs.readlinkSync(link);
  return target === path.join(source, name) || target === path.join(canonicalSource, name);
}

// Check the entire catalog before changing links, including during a Git checkout.
const { schema_version, skills } = JSON.parse(fs.readFileSync(catalog, 'utf8'));
assert(schema_version === 1 && Array.isArray(skills) && skills.length, 'Invalid skills catalog');
const names = new Set();
for (const entry of skills) {
  const { name } = entry;
  assert(typeof name === 'string' && name.length <= 64 && validName.test(name) && !names.has(name), 'Invalid or duplicate skill name');
  assert.equal(entry.path, '.agents/skills/' + name);
  assert(fs.lstatSync(path.join(source, name)).isDirectory(), name);
  assert(fs.lstatSync(path.join(source, name, 'SKILL.md')).isFile(), name);
  names.add(name);
}

for (const client of ['.agents', '.claude']) {
  const directory = path.join(home, client, 'skills');
  fs.mkdirSync(directory, { recursive: true });
  const pending = new Set(names);
  for (const entry of fs.readdirSync(directory, { withFileTypes: true })) {
    const { name } = entry;
    if (!validName.test(name)) continue;
    const link = path.join(directory, name);
    // Only manage exact links into this checkout, even if their target disappeared.
    const managed = entry.isSymbolicLink() && isManaged(link, name);
    if (pending.delete(name)) {
      if (!managed) console.warn('Preserving existing skill:', link);
    } else if (managed) {
      fs.unlinkSync(link);
      console.log('Unlinked', link);
    }
  }
  for (const name of pending) {
    const link = path.join(directory, name);
    const target = path.join(source, name);
    try {
      fs.symlinkSync(target, link);
      console.log('Linked', link);
    } catch (error) {
      // The creator can install the same link while launchd is reconciling it.
      if (error.code !== 'EEXIST') throw error;
      if (!fs.lstatSync(link).isSymbolicLink() || !isManaged(link, name)) {
        console.warn('Preserving existing skill:', link);
      }
    }
  }
}
