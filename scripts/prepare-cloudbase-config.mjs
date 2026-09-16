import fs from 'node:fs';
import path from 'node:path';

const envId = process.env.CLOUDBASE_ENV_ID;
if (!envId) {
  console.error('CLOUDBASE_ENV_ID is required');
  process.exit(1);
}

const configPath = path.resolve('cloudbaserc.json');
const raw = fs.readFileSync(configPath, 'utf8');
const rendered = raw.replaceAll('__CLOUDBASE_ENV_ID__', envId);
fs.writeFileSync(configPath, rendered);
console.log(`Prepared CloudBase config for ${envId}`);
