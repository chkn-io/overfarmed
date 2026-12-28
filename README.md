<img src="public/logo.svg" alt="Overfarmed" width="360">

# Overfarmed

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
    GOTRUE_SITE_URL=https://overfarmed.percian.space
    ADDITIONAL_REDIRECT_URLS=https://overfarmed.percian.space/**
    SMTP_HOST=smtp.resend.com
    SMTP_PORT=587
    SMTP_USER=resend
    SMTP_PASS=your Resend API key
    SMTP_ADMIN_EMAIL=noreply@percian.space
    SMTP_SENDER_NAME=Overfarmed

This example uses Resend, with `percian.space` verified there first. Another email service works the same way.
If `ENABLE_EMAIL_AUTOCONFIRM` is `true`, players skip verification.

## 4. Put the game online

On Netlify: import this repository, then add two environment variables and deploy.
The build settings come from `netlify.toml`.

- `SUPABASE_URL` = `https://supabase-game.sanmigueldeorion.com`
- `SUPABASE_ANON_KEY` = the value of `SERVICE_SUPABASEANON_KEY` in Coolify, under your Supabase service's environment variables

The anon key is meant to be public. Never use `SERVICE_SUPABASESERVICE_KEY`: the build stops if you do.
Without the anon key, the game opens but login and online play stay off.

On Coolify instead: add this repository with build pack Dockerfile, port 80, and the same two variables.

## Files

- `public/index.html` the game
- `public/net.js` live rooms and online saves
- `public/supabase.js` Supabase's own library, version 2.120.0
- `setup.sql`, `setup-accounts.sql` tables and their access rules
- `netlify.toml` Netlify build settings
- `Dockerfile`, `docker/` how the server runs it
