import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const [claude, codex, envFile] = process.argv.slice(2);
const desired = {
  outlook: ['outlook-mcp', 'server'],
  'slack-copilot': ['slack-copilot-mcp', 'server', '--env-file', envFile],
};

// Query successfully before adding anything. Never remove user registrations.
for (const bin of [claude, codex]) {
  if (!fs.existsSync(bin)) continue;
  const isClaude = bin === claude;
  const file = path.join(os.homedir(), '.claude.json');
  const servers = isClaude
    ? (fs.existsSync(file) ? JSON.parse(fs.readFileSync(file, 'utf8')).mcpServers ?? {} : {})
    : Object.fromEntries(JSON.parse(execFileSync(bin, ['mcp', 'list', '--json'], { encoding: 'utf8' }))
        .map(server => [server.name, server.transport]));
  for (const [name, command] of Object.entries(desired)) {
    if (Object.hasOwn(servers, name)) {
      const current = servers[name];
      if (JSON.stringify([current?.command, ...(current?.args ?? [])]) !== JSON.stringify(command)) {
        console.warn('Keeping customized MCP registration:', bin, name);
      }
      continue;
    }
    const scope = isClaude ? ['--scope', 'user'] : [];
    execFileSync(bin, ['mcp', 'add', ...scope, name, '--', ...command], { stdio: 'inherit' });
  }
}
