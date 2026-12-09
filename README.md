# Mohannad Menu: QR menu + orders + kitchen + owner dashboard

Static site (HTML/JS/CSS, no build step). Backend: Supabase (Auth, Postgres with RLS, Storage, pg_cron).

## Files
- index.html: customer menu (open as ?t=TABLE_NUMBER)
- kitchen.html: kitchen screen (login, roles kitchen/manager/owner)
- dashboard.html: owner/manager dashboard with separate sections: Home (stats + weekly chart), Orders, Menu (add/edit/hide), Staff, Expenses + profit, Reports (best/worst sellers, peak hours, monthly report print/CSV), Tables + QR printing, History, Settings + accounts (owner only)
- qrcode.js: QR generator (qrcode-generator, MIT)
- config.js: BRAND (name, colors, currency) and the public Supabase URL + anon key
- db.js, auth.js: data and login layer
- menu.json, img/: menu data and food photos
- qr/: table QR codes (point to the live URL)
- admin/: optional Decap CMS config
- backend.sql: full database setup (tables, RLS, functions, pg_cron)
- version.json: build id. Bump it together with the version string in the 3 html files on each deploy so phones reload.
- BRANDING.md: how to re-brand for another restaurant

## Run locally in Visual Studio Code
1. Open the folder in VS Code.
2. Install the "Live Server" extension, right click index.html, Open with Live Server (or run `python3 -m http.server 8000` in the folder).
3. Open http://localhost:8000/?t=1 , /kitchen.html , /dashboard.html

The anon key in config.js is public by design; data is protected by the RLS rules in backend.sql. Never put a service-role key in this project.

## Own backend
1. Create a free Supabase project.
2. SQL editor: run backend.sql.
3. Authentication: create the owner and kitchen users, then insert their roles into public.profiles (role 'owner', 'manager' or 'kitchen'). More accounts can be created later from Dashboard > Settings > Accounts.
4. Put your project URL and anon key in config.js.

## Deploy (free)
Push the folder to a GitHub repo and enable Pages (Settings > Pages > main / root). Regenerate the QR codes if the URL changes.
