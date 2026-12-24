# Setup, deploy and test

## Supabase
1. Back up first: export your tables from the Table Editor and keep the old index.html.
2. SQL Editor: run `002_vault.sql` once. Do not run 001. If it errors, nothing changed; send me the message.
3. Authentication, Email provider: enabled, "Confirm email" on, minimum password length 8.
4. Authentication, URL Configuration:
   - Site URL: https://adi-s-script-vault-roblox-script-li.vercel.app/
   - Redirect URLs: the same address
5. Set up custom SMTP (for example Brevo) under Authentication, Emails, SMTP Settings. Supabase's built-in email only reaches your own team members (2 per hour), so visitors would get no verification or reset mail.
6. Only after step 2 succeeds, turn "Allow new users to sign up" on.

## Deploy
Put `index.html`, `vault-account.js` and `vault.css` in the same folder (the repo root) and deploy to Vercel as usual. Never add a service_role key.

## Test on the live site
1. Logged out: Scripts, Executors and Games load.
2. Create an account with a second email, verify it, log in, tap PROFILE: Player ID shows.
3. Change avatar and username. A second rename is refused.
4. That account sees no Control Center.
5. Admin login: add, edit and delete still work. USERS, suspend the test account: it is signed out on reload.
6. Reactivate it, then delete it from its profile using its password.
7. Forgot password: the emailed link opens the site and lets you set a new one.
