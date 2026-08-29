// 通过 MCP stdio 协议调用 TapTap Maker 工具（Linux 沙箱版）
// 用法: node _mcp_call.js list
//       node _mcp_call.js <tool_name> '<json_args>'
const { spawn } = require('child_process');

const toolName = process.argv[2];
const mode = process.argv[2] === 'list' ? 'list' : 'call';
const toolArgs = (mode === 'call' && process.argv[3]) ? JSON.parse(process.argv[3]) : {};

const makerJs = '/root/.taptap-maker/mcp-runtime/0.0.30/dist/maker.js';
const projectDir = process.cwd();

const child = spawn('node', [makerJs], {
  cwd: projectDir,
  env: { ...process.env, TAPTAP_MCP_CLIENT_IDE: 'claude' },
  stdio: ['pipe', 'pipe', 'pipe']
});

let buffer = '';
const pending = new Map();
let nextId = 1;

child.stdout.on('data', (chunk) => {
  buffer += chunk.toString();
  let idx;
  while ((idx = buffer.indexOf('\n')) >= 0) {
    const line = buffer.slice(0, idx).trim();
    buffer = buffer.slice(idx + 1);
    if (!line) continue;
    try {
      const msg = JSON.parse(line);
      if (msg.id && pending.has(msg.id)) {
        pending.get(msg.id)(msg);
        pending.delete(msg.id);
      } else if (msg.method) {
        if (msg.id !== undefined && msg.method === 'ping') {
          child.stdin.write(JSON.stringify({ jsonrpc: '2.0', id: msg.id, result: {} }) + '\n');
        }
      }
    } catch (e) { /* ignore non-JSON lines */ }
  }
});

let stderrLog = '';
child.stderr.on('data', (c) => { stderrLog += c.toString(); });

function send(obj) {
  child.stdin.write(JSON.stringify(obj) + '\n');
}

function request(method, params, timeoutMs) {
  return new Promise((resolve, reject) => {
    const id = nextId++;
    const timer = setTimeout(() => reject(new Error('timeout waiting for ' + method + '\nstderr: ' + stderrLog.slice(-2000))), timeoutMs || 30000);
    pending.set(id, (msg) => { clearTimeout(timer); resolve(msg); });
    send({ jsonrpc: '2.0', id, method, params });
  });
}

async function main() {
  const init = await request('initialize', {
    protocolVersion: '2024-11-05',
    capabilities: {},
    clientInfo: { name: 'trae-cli-bridge', version: '1.0.0' }
  }, 30000);
  console.log('=== initialized, server: ' + JSON.stringify(init.result && init.result.serverInfo));

  send({ jsonrpc: '2.0', method: 'notifications/initialized' });

  if (mode === 'list') {
    const tools = await request('tools/list', {}, 30000);
    const list = (tools.result && tools.result.tools) || [];
    for (const t of list) {
      console.log('--- ' + t.name);
      console.log('    desc: ' + (t.description || '').slice(0, 200).replace(/\n/g, ' '));
      console.log('    schema: ' + JSON.stringify(t.inputSchema).slice(0, 600));
    }
    child.kill();
    return;
  }

  console.log('=== calling tool: ' + toolName);
  const res = await request('tools/call', {
    name: toolName,
    arguments: toolArgs
  }, 600000);

  console.log('=== result:');
  if (res.error) {
    console.log('ERROR: ' + JSON.stringify(res.error));
  } else {
    const content = res.result && res.result.content;
    if (content) {
      for (const c of content) {
        if (c.type === 'text') console.log(c.text);
        else console.log(JSON.stringify(c).slice(0, 5000));
      }
    } else {
      console.log(JSON.stringify(res.result).slice(0, 5000));
    }
  }
  child.kill();
}

main().catch(e => { console.error('FATAL: ' + e.message); child.kill(); process.exit(1); });
