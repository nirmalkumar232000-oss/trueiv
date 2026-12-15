import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const output = path.join(root, 'dist');

function loadLocalEnv(file) {
  if (!fs.existsSync(file)) return;
  const content = fs.readFileSync(file, 'utf8');
  for (const rawLine of content.split(/\r?\n/)) {
    const line = rawLine.trim();
    if (!line || line.startsWith('#')) continue;
    const match = line.match(/^([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)$/);
    if (!match) continue;
    const key = match[1];
    let value = match[2].trim();
    if ((value.startsWith('"') && value.endsWith('"')) || (value.startsWith("'") && value.endsWith("'"))) {
      value = value.slice(1, -1);
    }
    if (process.env[key] === undefined) process.env[key] = value;
  }
}

loadLocalEnv(path.join(root, '.env'));

const supabaseUrl = (process.env.SUPABASE_URL || '').trim().replace(/\/+$/, '');
const publishableKey = (process.env.SUPABASE_PUBLISHABLE_KEY || '').trim();

if (supabaseUrl) {
  let parsed;
  try { parsed = new URL(supabaseUrl); } catch { throw new Error('SUPABASE_URL must be a valid URL.'); }
  if (parsed.protocol !== 'https:' || !parsed.hostname.endsWith('.supabase.co')) {
    throw new Error('SUPABASE_URL must be an HTTPS Supabase project URL.');
  }
}
if (publishableKey && !(publishableKey.startsWith('sb_publishable_') || publishableKey.startsWith('eyJ'))) {
  throw new Error('SUPABASE_PUBLISHABLE_KEY must be a Supabase publishable/anon key. Never use a secret or service-role key in the browser.');
}

fs.rmSync(output, { recursive: true, force: true });
fs.mkdirSync(output, { recursive: true });
fs.copyFileSync(path.join(root, 'index.html'), path.join(output, 'index.html'));
fs.copyFileSync(path.join(root, 'admin.html'), path.join(output, 'admin.html'));

const publicConfig = {
  SUPABASE_URL: supabaseUrl,
  SUPABASE_PUBLISHABLE_KEY: publishableKey,
};
fs.writeFileSync(
  path.join(output, 'supabase-config.js'),
  `// Generated during build. Contains public browser values only.\nwindow.TRUEIV_CONFIG = Object.freeze(${JSON.stringify(publicConfig, null, 2)});\n`,
  'utf8',
);

const assets = path.join(root, 'assets');
if (fs.existsSync(assets)) fs.cpSync(assets, path.join(output, 'assets'), { recursive: true });

if (!supabaseUrl || !publishableKey) {
  console.warn('WARNING: Supabase frontend configuration is incomplete. The site will deploy, but backend checks/submissions will not work until SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY are set in Netlify.');
} else {
  console.log('Supabase public configuration generated.');
}
console.log(`TRUE IV static site built to ${output}`);
