// Online play and saves through Supabase. The game (index.html) uses window.farmNet.
(() => {
  const cfg = window.GAME_CONFIG || {};
  const ready = !!(cfg.url && cfg.anonKey && window.supabase);
  const client = ready ? window.supabase.createClient(cfg.url, cfg.anonKey, {
    auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true, storageKey: 'fbf-login' },
    realtime: { params: { eventsPerSecond: 30 } },
  }) : null;

  // Joins a room. Everyone shares one small state object; each player owns their own.
  // onStatus(true/false) tells whether the live connection is up.
  function join(code, onPeers, onStatus) {
    const peer = Math.random().toString(36).slice(2, 12);
    const mine = {}, others = new Map();
    let up = false, dirty = false, urgent = false, lastSent = 0, timer = 0, notify = 0, closed = false;
    const list = () => [{ peer, sameTab: true, isMe: true, kind: 'viewer', presence: { ...mine }, updatedAt: Date.now() }, ...others.values()];
    const changed = () => { if (!notify) notify = setTimeout(() => { notify = 0; if (!closed) onPeers({ peers: list() }); }, 16); };

    const channel = client.channel('farm-' + code, { config: { broadcast: { self: false, ack: false } } });
    const live = () => up && client.realtime.isConnected();
    const flush = () => {
      timer = 0; if (!dirty || !live()) return;
      dirty = urgent = false; lastSent = Date.now();
      channel.send({ type: 'broadcast', event: 's', payload: { id: peer, p: mine } });
    };
    // actions go out at once; walking is sent less often as the crew grows
    const plan = () => {
      if (!up) return;
      const gap = urgent ? 70 : Math.max(120, others.size * 18), wait = Math.max(0, lastSent + gap - Date.now());
      clearTimeout(timer); timer = setTimeout(flush, wait);
    };
    channel.on('broadcast', { event: 's' }, ({ payload: m }) => {
      if (!m || typeof m.id !== 'string' || !/^[a-z0-9]{4,12}$/.test(m.id) || m.id === peer || !m.p || typeof m.p !== 'object') return;
      if (!others.has(m.id)) { if (others.size > 40) return; dirty = urgent = true; plan(); }
      others.set(m.id, { peer: m.id, sameTab: false, isMe: false, kind: 'viewer', presence: m.p, updatedAt: Date.now() });
      changed();
    });
    channel.on('broadcast', { event: 'bye' }, ({ payload: m }) => { if (m && others.delete(m.id)) changed(); });
    channel.subscribe((status) => {
      const now = status === 'SUBSCRIBED';
      if (now !== up) { up = now; onStatus(up); }
      if (up) { dirty = urgent = true; plan(); changed(); }
    });
    const sweep = setInterval(() => { let gone = false; for (const [k, v] of others) if (Date.now() - v.updatedAt > 12000) gone = others.delete(k) || gone; if (gone) changed(); }, 2000);
    addEventListener('pagehide', () => { if (live()) channel.send({ type: 'broadcast', event: 'bye', payload: { id: peer } }); });

    return {
      code,
      presence(patch) {
        let any = false, fast = false;
        for (const k in patch) {
          const v = patch[k];
          if (v === null) { if (k in mine) { delete mine[k]; any = fast = true; } continue; }
          if (JSON.stringify(mine[k]) === JSON.stringify(v)) continue;
          mine[k] = v; any = true; if (!['x', 'y', 's', 'hb'].includes(k)) fast = true;
        }
        if (any) { dirty = true; urgent = urgent || fast; plan(); changed(); }
        return Promise.resolve();
      },
      leave() { closed = true; clearInterval(sweep); if (live()) channel.send({ type: 'broadcast', event: 'bye', payload: { id: peer } }); setTimeout(() => client.removeChannel(channel), 200); },
    };
  }

  const load = async (ids) => {
    if (!client || !ids.length) return [];
    const { data, error } = await client.rpc('farm_load', { p_ids: ids });
    if (error) throw error;
    return (data || []).map((r) => ({ id: r.id, pg: r.stars, who: Array.isArray(r.crew) ? r.crew.filter((n) => typeof n === 'string') : [], at: Date.parse(r.updated_at) || Date.now() }));
  };
  const save = async (s) => {
    if (!client) return false;
    const { error } = await client.rpc('farm_save', { p_id: s.id, p_stars: s.pg, p_crew: s.who });
    if (error) throw error;
    return true;
  };

  // ---- accounts
  const rpc = async (name, args) => { const { data, error } = await client.rpc(name, args); if (error) throw error; return data; };
  const row = (r) => ({ id: r.id, pg: r.stars, who: Array.isArray(r.crew) ? r.crew.filter((n) => typeof n === 'string') : [], at: Date.parse(r.updated_at) || Date.now() });
  const say = (e) => {
    const c = e?.code || '', m = e?.message || '';
    if (c === 'invalid_credentials' || /invalid login/i.test(m)) return 'Wrong email or password.';
    if (c === 'user_already_exists' || c === 'email_exists' || /already (been )?registered/i.test(m)) return 'That email already has an account. Log in instead.';
    if (c === 'email_not_confirmed' || /not confirmed/i.test(m)) return 'Confirm your email first. Check your inbox.';
    if (c === 'weak_password') return 'Choose a longer password.';
    if (c === 'email_address_invalid' || c === 'validation_failed') return 'Check the email address.';
    if (c === 'signup_disabled') return 'New accounts are turned off.';
    if (c.includes('rate_limit')) return 'Too many tries. Wait a minute and try again.';
    if (/sending confirmation/i.test(m)) return 'The server could not send the confirmation email.';
    return 'Could not reach the server. Try again.';
  };
  const PICTURE = /^[0-9a-f-]{36}\/avatar\.jpg\?v=\d{1,14}$/;
  const account = {
    say,
    async user() { if (!client) return null; const { data } = await client.auth.getSession(); return data.session?.user || null; },
    // returns 'in' when signed in at once, or 'confirm' when an email must be confirmed first
    async signUp(email, password) {
      const { data, error } = await client.auth.signUp({ email, password });
      if (error) throw error;
      if (data.session) return 'in';
      if (data.user && data.user.identities && !data.user.identities.length) throw { code: 'user_already_exists' };
      return 'confirm';
    },
    async signIn(email, password) { const { error } = await client.auth.signInWithPassword({ email, password }); if (error) throw error; },
    async signOut() { await client.auth.signOut({ scope: 'local' }); },
    async profile() { return (await rpc('farm_profile'))?.[0] || null; },
    setProfile: (name, style, picture) => rpc('farm_profile_set', { p_name: name, p_style: style, p_picture: picture }),
    mine: async () => ((await rpc('farm_mine')) || []).map(row),
    link: (ids) => rpc('farm_link', { p_ids: ids }),
    unlink: (id) => rpc('farm_unlink', { p_id: id }),
    async upload(blob) {
      const u = await account.user(); if (!u) throw new Error('sign in first');
      const path = u.id + '/avatar.jpg';
      const { error } = await client.storage.from('farm-pictures').upload(path, blob, { upsert: true, contentType: 'image/jpeg', cacheControl: '31536000' });
      if (error) throw error;
      return path + '?v=' + Date.now();
    },
    async dropPicture() { const u = await account.user(); if (u) await client.storage.from('farm-pictures').remove([u.id + '/avatar.jpg']); },
    // other players send only a path, so a picture can never point to another website
    url: (p) => (cfg.url && typeof p === 'string' && PICTURE.test(p) ? cfg.url + '/storage/v1/object/public/farm-pictures/' + p : ''),
  };
  window.farmNet = { ready, join, load, save, account };
})();
