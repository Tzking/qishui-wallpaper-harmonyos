import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { spawnSync } from 'node:child_process';

const projectRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const devEcoHome = process.env.DEVECO_HOME || 'D:\\Softwares\\DevEco Studio';
const javaHome = path.join(devEcoHome, 'jbr');
const node = path.join(devEcoHome, 'tools', 'node', 'node.exe');
const hvigor = path.join(devEcoHome, 'tools', 'hvigor', 'bin', 'hvigorw.js');
if (!fs.existsSync(node) || !fs.existsSync(hvigor)) {
  console.error('Set DEVECO_HOME to your DevEco Studio installation directory.');
  process.exit(1);
}
const mode = process.argv.includes('--release') ? 'release' : 'debug';
const result = spawnSync(node, [hvigor, '--mode', 'module', '-p', 'product=default', '-p',
  'module=entry@default', '-p', `buildMode=${mode}`, 'assembleHap', '--no-daemon'], {
  cwd: projectRoot,
  stdio: 'inherit',
  env: { ...process.env, JAVA_HOME: javaHome, DEVECO_SDK_HOME: path.join(devEcoHome, 'sdk'),
    Path: `${path.join(javaHome, 'bin')};${process.env.Path || process.env.PATH || ''}` }
});
if (result.error) console.error(result.error.message);
process.exit(result.status ?? 1);
