import assert from 'node:assert/strict'
import { spawn } from 'node:child_process'
import { mkdtemp, rm } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { createInterface } from 'node:readline'
import { test } from 'node:test'
import { fileURLToPath } from 'node:url'

test('stdio supports both lifecycles and never acts on notifications', { timeout: 8000 }, async t => {
  const directory = await mkdtemp(join(tmpdir(), 'hype-probe-'))
  const server = spawn(process.execPath, [fileURLToPath(new URL('bin/hype-mcp.js', import.meta.url))], {
    env: { ...process.env, HYPE_DEBUG_SOCKET_DIR: directory },
    stdio: ['pipe', 'pipe', 'inherit']
  })
  t.after(async () => { server.kill(); await rm(directory, { recursive: true, force: true }) })
  const lines = createInterface({ input: server.stdout })[Symbol.asyncIterator]()
  const send = (id, method, params = {}) =>
    server.stdin.write(JSON.stringify({ jsonrpc: '2.0', id, method, params }) + '\n')
  async function read(id) {
    const response = JSON.parse((await lines.next()).value)
    assert.equal(response.id, id)
    assert.equal(response.jsonrpc, '2.0')
    return response
  }
  send(0, 'initialize', { protocolVersion: '2025-03-26', capabilities: {}, clientInfo: { name: 'fixture', version: '1' } })
  assert.equal((await read(0)).result.protocolVersion, '2025-03-26')
  send(undefined, 'notifications/initialized')
  send(undefined, 'tools/call', { name: 'hype_active_session' })
  const version = 'io.modelcontextprotocol/protocolVersion'
  const _meta = { [version]: '2026-07-28', 'io.modelcontextprotocol/clientCapabilities': {} }
  send(1, 'server/discover', { _meta })
  assert.equal((await read(1)).result.supportedVersions[0], '2026-07-28')
  send(2, 'tools/call', { name: 'unknown', _meta })
  assert.equal((await read(2)).error.code, -32602)
  send(3, 'tools/list', { _meta: { [version]: '2099-01-01' } })
  assert.equal((await read(3)).error.code, -32022)
  send(4, 'tools/call', { name: 'hype_active_session', _meta })
  assert.equal((await read(4)).result.isError, false)
})
