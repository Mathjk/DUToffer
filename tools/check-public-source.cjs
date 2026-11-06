const fs = require('fs');
const path = require('path');
const { spawnSync } = require('child_process');
const root = path.resolve(__dirname, '..');
const ignored = new Set(['.git', 'node_modules', 'oh_modules', 'build', '.hvigor', '.idea', '.preview', 'artifacts']);
const listed = spawnSync('git', ['ls-files', '-z'], { cwd: root, encoding: 'utf8' });
function walk(directory) {
  return fs.readdirSync(directory, { withFileTypes: true }).flatMap(entry => {
    if (ignored.has(entry.name)) return [];
    const full = path.join(directory, entry.name);
    return entry.isDirectory() ? walk(full) : [path.relative(root, full).split(path.sep).join('/')];
  });
}
const files = listed.status === 0 && listed.stdout ? listed.stdout.split('\0').filter(Boolean) : walk(root);
const findings = [];
for (const file of files) {
  if (/(^|\/)(signature|signing|certificates|\.bundle-flow|review-[^/]*|\.cache)(\/|$)/i.test(file) ||
      /\.(p12|pfx|jks|keystore|pem|key|cer|crt|csr|p7b|hap|hsp|app|hqf|log|zip|har)$/i.test(file) ||
      /(^|\/)\.env(?:\.|$)/.test(file)) findings.push({ file, kind: 'private artifact' });
  const bytes = fs.readFileSync(path.join(root, file));
  if (/\.png$/i.test(file)) continue;
  if (bytes.includes(0)) { findings.push({ file, kind: 'unexpected binary' }); continue; }
  const text = bytes.toString('utf8');
  const patterns = {
    'private key': /-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----/,
    'GitHub token': /\bgh[pousr]_[A-Za-z0-9]{20,}/,
    'GitHub fine grained token': /\bgithub_pat_[A-Za-z0-9_]{30,}/,
    'personal Windows directory': /[A-Za-z]:[\\/]Users[\\/][^\s'"<>]+/,
    'phone number': /\b1[3-9]\d{9}\b/,
    'personal hosted agreement': /agreementId=\d+/,
  };
  for (const [kind, pattern] of Object.entries(patterns)) if (pattern.test(text)) findings.push({ file, kind });
  for (const email of text.match(/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/g) || []) {
    if (!/@(?:example\.(?:com|org|net)|[^@]+\.invalid)$/i.test(email)) findings.push({ file, kind: 'contact email' });
  }
}
if (findings.length) {
  console.error(JSON.stringify(findings, null, 2)); process.exitCode = 1;
} else {
  console.log(`Public-source checks passed: ${files.length} files.`);
}
