
# BISA — Let’s Do Business & Share Ideas

Multi-page campus business directory built with HTML, CSS, vanilla JavaScript and Supabase.

## Setup
1. Run `supabase-schema.sql` in your Supabase SQL Editor. Back up existing data first.
2. In Supabase Authentication > Providers, enable Email and Google. Add your production and preview website URLs under Authentication URL Configuration.
3. Register the account you want to use as administrator. Confirm the email.
4. In Supabase SQL Editor, run `update public.profiles set role='admin' where email='YOUR-EMAIL-ADDRESS';` with your exact admin email.
5. Open `accounts.html`, sign in, and the private dashboard will appear for that admin profile.
6. GitHub pushes to the connected Vercel production branch trigger deployments.

## Admin dashboard
The BISA wordmark in the footer links to `accounts.html`. The dashboard is only displayed when Supabase confirms that the signed-in profile has the admin role. Use the dashboard to approve/reject business submissions, edit website text and vendor policy, upload homepage slideshow images, inspect messages, and manage profile roles.

## Vendor submissions and image uploads
A signed-in vendor can submit a business with multiple optional photos. Files upload to the public `bisa-media` bucket; the business remains pending until approved. BISA then shows a confirmation notice that the team will review the submission and contact the vendor.

## Passwords and Google sign-in
Each requester creates their own password during registration. Existing users can use Forgot password to receive a reset email. Google sign-in is handled by Supabase OAuth; you must enable Google in Supabase and configure the Google OAuth client credentials and redirect URI in the Google Cloud console.

## Security notes
The browser uses only the Supabase publishable key. RLS policies enforce database permissions; never put a service-role or secret key in client code. Promote the first admin using the trusted SQL command above. Admin UI visibility is not itself security.
