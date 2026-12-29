const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET,POST,OPTIONS',
  'Access-Control-Allow-Headers': 'Content-Type,Authorization,X-Device-Token',
};
const json = (data, status = 200) => new Response(JSON.stringify(data), { status, headers: { ...cors, 'Content-Type': 'application/json' } });
const bearer = (r) => (r.headers.get('Authorization') || '').replace(/^Bearer\s+/i, '');

export default {
  async fetch(request, env) {
    if (request.method === 'OPTIONS') return new Response(null, { headers: cors });
    const url = new URL(request.url);
    const deviceId = url.searchParams.get('deviceId') || 'pump-01';

    // Device-to-cloud authentication. Set DEVICE_TOKEN as a Worker secret.
    if (url.pathname.startsWith('/api/device/')) {
      if (!env.DEVICE_TOKEN || request.headers.get('X-Device-Token') !== env.DEVICE_TOKEN) return json({ error: 'unauthorized_device' }, 401);
      if (request.method === 'POST' && url.pathname === '/api/device/status') {
        const body = await request.json().catch(() => null);
        if (!body || typeof body !== 'object') return json({ error: 'invalid_json' }, 400);
        await env.DB.prepare('INSERT INTO devices(device_id,status_json,updated_at) VALUES(?1,?2,?3) ON CONFLICT(device_id) DO UPDATE SET status_json=excluded.status_json, updated_at=excluded.updated_at')
          .bind(deviceId, JSON.stringify(body), Date.now()).run();
        return json({ ok: true });
      }
      if (request.method === 'GET' && url.pathname === '/api/device/poll') {
        const row = await env.DB.prepare('SELECT pending_command, command_id FROM devices WHERE device_id=?1').bind(deviceId).first();
        if (!row || !row.pending_command) return json({ command: null });
        await env.DB.prepare('UPDATE devices SET pending_command=NULL, command_id=NULL, command_created_at=NULL WHERE device_id=?1').bind(deviceId).run();
        return json({ command: row.pending_command, commandId: row.command_id });
      }
      return json({ error: 'not_found' }, 404);
    }

    // App-to-cloud authentication. Set APP_TOKEN as a Worker secret.
    if (!env.APP_TOKEN || bearer(request) !== env.APP_TOKEN) return json({ error: 'unauthorized_app' }, 401);
    if (request.method === 'GET' && url.pathname === '/api/status') {
      const row = await env.DB.prepare('SELECT status_json, updated_at FROM devices WHERE device_id=?1').bind(deviceId).first();
      if (!row) return json({ online: false, message: 'هنوز وضعیتی از دستگاه دریافت نشده است' });
      let status = {};
      try { status = JSON.parse(row.status_json); } catch {}
      return json({ ...status, online: Date.now() - row.updated_at < 30000, lastSeen: row.updated_at });
    }
    if (request.method === 'POST' && url.pathname === '/api/command') {
      const body = await request.json().catch(() => null);
      const action = body?.action;
      if (!['on', 'off', 'auto'].includes(action)) return json({ error: 'invalid_action' }, 400);
      const id = crypto.randomUUID();
      await env.DB.prepare('INSERT INTO devices(device_id,status_json,updated_at,pending_command,command_id,command_created_at) VALUES(?1,\'{}\',?2,?3,?4,?2) ON CONFLICT(device_id) DO UPDATE SET pending_command=excluded.pending_command, command_id=excluded.command_id, command_created_at=excluded.command_created_at')
        .bind(deviceId, Date.now(), action, id).run();
      return json({ ok: true, commandId: id, message: 'فرمان در صف ارسال قرار گرفت' }, 202);
    }
    return json({ error: 'not_found' }, 404);
  }
};
