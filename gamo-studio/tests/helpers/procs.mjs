// Process facts for tests: members of a process group, environment of a pid, listening sockets of a pid.
import fs from 'node:fs';

export function groupMembers(pgid) {
  const out = [];
  for (const d of fs.readdirSync('/proc')) {
    if (!/^\d+$/.test(d)) continue;
    try { const st = fs.readFileSync(`/proc/${d}/stat`, 'utf8'); const f = st.slice(st.lastIndexOf(')') + 2).split(' '); if (Number(f[2]) === pgid && f[0] !== 'Z') out.push({ pid: Number(d), cmd: fs.readFileSync(`/proc/${d}/cmdline`, 'utf8').replace(/\0/g, ' ').trim() }); } catch {}
  }
  return out;
}
export function environOf(pid) {
  return Object.fromEntries(fs.readFileSync(`/proc/${pid}/environ`, 'utf8').split('\0').filter(Boolean).map((l) => [l.slice(0, l.indexOf('=')), l.slice(l.indexOf('=') + 1)]));
}
/** TCP sockets in LISTEN state owned by `pid`: [{address, port}] (IPv4 and IPv6). */
export function listeningTcp(pid) {
  const inodes = new Set();
  for (const fd of fs.readdirSync(`/proc/${pid}/fd`)) { try { const l = fs.readlinkSync(`/proc/${pid}/fd/${fd}`); const m = /^socket:\[(\d+)\]$/.exec(l); if (m) inodes.add(m[1]); } catch {} }
  const out = [];
  for (const [file, v6] of [['/proc/net/tcp', false], ['/proc/net/tcp6', true]]) {
    let lines = []; try { lines = fs.readFileSync(file, 'utf8').trim().split('\n').slice(1); } catch {}
    for (const l of lines) {
      const f = l.trim().split(/\s+/); if (f[3] !== '0A' || !inodes.has(f[9])) continue;
      const [hex, port] = f[1].split(':');
      const addr = v6 ? hex : hex.match(/../g).reverse().map((h) => parseInt(h, 16)).join('.');
      out.push({ address: addr, port: parseInt(port, 16) });
    }
  }
  return out;
}
export const sleep = (ms) => new Promise((ok) => setTimeout(ok, ms));
export async function until(fn, timeoutMs, stepMs = 100) { const t0 = Date.now(); for (;;) { const v = await fn(); if (v) return v; if (Date.now() - t0 > timeoutMs) return null; await sleep(stepMs); } }
