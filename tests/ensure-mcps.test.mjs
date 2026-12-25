import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';

test('preserve custom MCPs and add only missing servers', t => {
  const home = fs.mkdtempSync(path.join(os.tmpdir(), 'mcp-'));
  t.after(() => fs.rmSync(home, { recursive: true, force: true }));
  const script = fileURLToPath(new URL('../scripts/ensure-mcps.mjs', import.meta.url));
  const bins = ['claude', 'codex'].map(name => path.join(home, name));
  for (const bin of bins) {
    fs.writeFileSync(bin, `#!/bin/sh
if [ "$2" = list ]; then
  echo '[{"name":"slack-copilot","transport":{"command":"custom"}}]'
else
  echo "$*" >> "$HOME/calls"
fi
`, { mode: 0o700 });
  }
  fs.writeFileSync(path.join(home, '.claude.json'), '{"mcpServers":{"outlook":{"command":"custom"}}}');
  const result = spawnSync(process.execPath, [script, ...bins, '/example/env'], {
    env: { HOME: home }, encoding: 'utf8',
  });
  assert.equal(result.status, 0, result.stderr);
  assert.deepEqual(fs.readFileSync(path.join(home, 'calls'), 'utf8').trim().split('\n'), [
    'mcp add --scope user slack-copilot -- slack-copilot-mcp server --env-file /example/env',
    'mcp add outlook -- outlook-mcp server',
  ]);
});
