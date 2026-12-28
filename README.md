# Full Basket Farm

A co-op farming and cooking game for 5 to 15 players. It uses Supabase for live play and saves.

## 1. Raise the live message limit

Supabase disconnects players above 100 live messages a second, which a crew of about 4 passes.
In Coolify, open your Supabase service > Edit Compose File, find `realtime-dev`, and add this line
to its `environment` list, lined up with the others:

    - TENANT_MAX_EVENTS_PER_SECOND=10000

Save and restart Supabase.

## 2. Create the tables

In Supabase, open SQL Editor and run these two files, in this order:

1. `setup.sql` saves
2. `setup-accounts.sql` accounts, avatars and pictures

## 3. Turn on email verification

New players must open a link in their email before they can log in. Supabase needs an email service (SMTP)
to send it. In the Supabase service's environment variables in Coolify, set these, then restart:

    ENABLE_EMAIL_AUTOCONFIRM=false
    GOTRUE_SITE_URL=https://game.sanmigueldeorion.com
    ADDITIONAL_REDIRECT_URLS=https://game.sanmigueldeorion.com/**
    SMTP_HOST=            from your email service
    SMTP_PORT=587
    SMTP_USER=            from your email service
    SMTP_PASS=            from your email service
    SMTP_ADMIN_EMAIL=     the address emails come from
    SMTP_SENDER_NAME=Full Basket Farm

If the game uses another address, such as one ending in netlify.app, use that instead.
If `ENABLE_EMAIL_AUTOCONFIRM` is `true`, players skip verification.

## 4. Put the game online

1. Put this folder in a GitHub repository (these files at the top level).
2. In Coolify, add a new resource from that repository. Build pack: Dockerfile. Port: 80.
3. Domain: `https://game.sanmigueldeorion.com` (point its DNS to the same server first).
4. Environment variables:
   - `SUPABASE_URL` = `https://supabase-game.sanmigueldeorion.com`
   - `SUPABASE_ANON_KEY` = your Supabase **anon** key
5. Deploy.

The anon key is meant to be public. Never use the `service_role` key: the game refuses to start with it.

## Files

- `public/index.html` the game
- `public/net.js` live rooms and online saves
- `public/supabase.js` Supabase's own library, version 2.120.0
- `setup.sql`, `setup-accounts.sql` tables and their access rules
- `Dockerfile`, `docker/` how the server runs it
