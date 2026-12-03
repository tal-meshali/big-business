// Re-records the golden games in shared/golden/ from the server's engine
// (see shared/golden/README.md). Run from server/: npm run golden.
// WHY a script: setting GOLDEN_WRITE inline in package.json does not work
// in the Windows command prompt.
import { spawnSync } from 'node:child_process';

const run = spawnSync('npx', ['vitest', 'run', 'src/engine/golden.test.ts'], {
  stdio: 'inherit',
  shell: process.platform === 'win32',
  env: { ...process.env, GOLDEN_WRITE: '1' },
});
process.exit(run.status ?? 1);
