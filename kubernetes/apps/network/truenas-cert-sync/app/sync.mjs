import { createPrivateKey, X509Certificate } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { createServer } from 'node:net';
import { once } from 'node:events';
import { connect } from 'node:tls';
import { setTimeout as sleep } from 'node:timers/promises';

const host = 'truenas.rafaribe.com';
const read = path => readFileSync(path, 'utf8');
const managedName = cert => 'certmanager_' + cert.fingerprint256.replaceAll(':', '').toLowerCase();

// Node's built-in WebSocket cannot take a custom TLS socket. Relay exactly
// one local connection through the same TLS session whose leaf we checked.
async function pinnedSocket(pin) {
  if (!/^([A-F0-9]{2}:){31}[A-F0-9]{2}$/.test(pin)) throw new Error('Invalid SHA-256 pin');
  const remote = connect({ host, servername: host, port: 443, rejectUnauthorized: false });
  remote.setTimeout(15000, () => remote.destroy(new Error('Bootstrap timeout')));
  await once(remote, 'secureConnect');
  if (remote.getPeerCertificate().fingerprint256 !== pin) {
    remote.destroy();
    throw new Error('TrueNAS bootstrap fingerprint mismatch');
  }

  const server = createServer(local => {
    server.close();
    local.on('error', () => remote.destroy());
    remote.on('close', () => local.destroy());
    local.on('close', () => remote.destroy());
    local.pipe(remote).pipe(local);
  });
  server.maxConnections = 1;
  server.listen(0, '127.0.0.1');
  await once(server, 'listening');
  return new WebSocket(`ws://127.0.0.1:${server.address().port}/api/current`);
}

async function login(pin) {
  const socket = pin ? await pinnedSocket(pin) : new WebSocket(`wss://${host}/api/current`);
  let sequence = 0;
  // Only one request is outstanding. Never log response bodies or credentials.
  function rpc(method, ...params) {
    return new Promise((resolve, reject) => {
      const id = ++sequence;
      const fail = () => reject(new Error(`TrueNAS request failed: ${method}`));
      socket.onerror = socket.onclose = fail;
      socket.onmessage = event => {
        const reply = JSON.parse(event.data);
        if (reply.id !== id) return;
        if (reply.error) fail();
        else resolve(reply.result);
      };
      socket.send(JSON.stringify({ jsonrpc: '2.0', id, method, params }));
    });
  }
  await new Promise((resolve, reject) => {
    socket.onopen = resolve;
    socket.onerror = () => reject(new Error('Check TrueNAS HTTPS trust and WebSocket endpoint'));
  });
  if (!await rpc('auth.login_with_api_key', read('/auth/api-key').trim())) {
    throw new Error('TrueNAS authentication failed');
  }
  return { rpc, close: () => socket.close() };
}

async function job(rpc, method, data) {
  const id = await rpc(method, data);
  for (let i = 0; i < 30; i++) {
    await sleep(1000);
    const [status] = await rpc('core.get_jobs', [['id', '=', id]]);
    if (status?.state === 'SUCCESS') return;
    if (!['WAITING', 'RUNNING'].includes(status?.state)) break;
  }
  throw new Error(`Check TrueNAS job ${id} for ${method}`);
}

function servedFingerprint() {
  return new Promise((resolve, reject) => {
    const socket = connect({ host, servername: host, port: 443 }, () => {
      resolve(socket.getPeerCertificate().fingerprint256);
      socket.end();
    });
    socket.setTimeout(4000, () => socket.destroy(new Error('TLS timeout')));
    socket.on('error', reject);
  });
}

async function main() {
  const certificate = read('/tls/tls.crt');
  const privatekey = read('/tls/tls.key');
  const leaf = new X509Certificate(certificate);
  if (!leaf.checkHost(host) || !leaf.checkPrivateKey(createPrivateKey(privatekey)) ||
      Date.now() < leaf.validFromDate || Date.now() >= leaf.validToDate) {
    throw new Error('Invalid certificate, hostname or private key');
  }

  const pin = process.env.BOOTSTRAP_SHA256;
  let api = await login(pin);
  const name = managedName(leaf);
  const existing = await api.rpc('certificate.query', [['name', '^', 'certmanager_']]);
  let target = existing.find(item => item.name === name);
  if (pin || await servedFingerprint() !== leaf.fingerprint256) {
    if (await api.rpc('system.general.checkin_waiting')) throw new Error('Pending GUI change');
    if (!target) {
      await job(api.rpc, 'certificate.create', {
        name, certificate, privatekey, create_type: 'CERTIFICATE_CREATE_IMPORTED',
      });
      [target] = await api.rpc('certificate.query', [['name', '=', name]]);
    }
    if (!target || new X509Certificate(target.certificate).fingerprint256 !== leaf.fingerprint256) {
      throw new Error('Imported certificate mismatch');
    }
    await api.rpc('system.general.update', {
      ui_certificate: target.id, ui_restart_delay: 3, rollback_timeout: 120,
    });
    api.close();
    for (let i = 0; i < 12; i++) {
      await sleep(5000);
      if (await servedFingerprint().catch(() => null) === leaf.fingerprint256) break;
    }
    if (await servedFingerprint() !== leaf.fingerprint256) throw new Error('GUI verification failed');
    api = await login();
    const config = await api.rpc('system.general.config');
    if (config.ui_certificate?.id !== target.id) throw new Error('GUI certificate changed');
    await api.rpc('system.general.checkin');
    console.log('Verified and confirmed new GUI certificate');
  } else {
    console.log('GUI already serves the expected certificate');
  }

  // Keep previous certificates until expiry. TrueNAS rejects deletion when in use.
  for (const item of existing) {
    if (!item.certificate || item.name === name) continue;
    const old = new X509Certificate(item.certificate);
    if (item.name === managedName(old) && old.validToDate < Date.now()) {
      await job(api.rpc, 'certificate.delete', item.id);
    }
  }
  api.close();
}

main().catch(error => {
  console.error(error.message);
  process.exit(1);
});
