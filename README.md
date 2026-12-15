# BISA — Campus Business Directory

A plain HTML, CSS and vanilla JavaScript directory backed by Supabase and hosted on Vercel.

## Files
- `index.html`: homepage and featured approved listings
- `explore.html`: searchable, category-filtered approved directory
- `business.html`: authenticated business submission form
- `about.html`: how BISA works and editable policy text
- `contact.html`: authenticated contact form
- `accounts.html`: authentication and role-gated admin workspace
- `styles.css`: shared responsive styling
- `supabase-config.js`: browser Supabase URL and publishable key
- `app.js`: shared page behaviour
- `supabase-schema.sql`: database tables, trigger and RLS policies
- `vercel.json`: static hosting headers and clean URLs

## Setup
1. Open the Supabase project SQL Editor and run `supabase-schema.sql`.
2. Create an account at `/accounts.html`, then confirm the email if confirmation is enabled.
3. In Supabase SQL Editor, promote your account: `update public.profiles set role='admin' where email='YOUR-ADMIN-EMAIL';`
4. Push this repository to the connected Vercel project. GitHub pushes to the configured production branch trigger deployments.
5. In Supabase Authentication URL Configuration, add the production site URL and any Vercel preview URLs to Site URL / Redirect URLs.

## Static environment variables
This project is plain static HTML. Vercel environment variables are not automatically injected into browser JavaScript. The supplied public Supabase URL and publishable key are configured in `supabase-config.js`. If you later introduce a build step, read build-time variables there and generate this config file. Never place a Supabase secret/service-role key in this repository or browser.

## Security
The publishable key is designed for public clients. RLS policies in the SQL schema control access. Admin access is granted only through the database profile role; hiding the interface is not the security boundary. Never let a user change their own role. The initial admin promotion is a one-time trusted SQL operation.

## Important
The SQL schema creates the new tables. Back up existing Supabase data before running it. The browser app does not upload files or expose privileged keys.