# TRUE IV — Netlify deployment + Supabase backend test

This is a plain HTML site packaged with a tiny Node build step. The build step copies the website to `dist/` and generates `supabase-config.js` from environment variables. Netlify publishes only `dist/`, so SQL migrations, Edge Function source, `.env.example`, and build scripts are not exposed as public website files.

## 1. Fix the Netlify root 404

The site entry page must be named `index.html` inside Netlify's publish directory. This package has `index.html` at the project root and builds it into `dist/index.html`.

For the existing GitHub-connected Netlify site:

1. Copy the contents of this package into the root of `nirmalkumar232000-oss/trueiv` (do not nest the folder).
2. Commit and push to the branch connected to Netlify.
3. In Netlify → Project configuration → Build & deploy → Build settings, use:
   - Base directory: blank / repository root
   - Build command: `node scripts/build.mjs`
   - Publish directory: `dist`
4. Trigger a new deploy. In Deploys → latest deploy → Deploy File Explorer, verify `/index.html` and `/supabase-config.js` exist.

The included `netlify.toml` already sets these build values. If Netlify has conflicting UI overrides, make them match the file.

## 2. Add the two frontend environment variables in Netlify

Open Netlify → Project configuration → Environment variables and add:

| Variable | Value |
|---|---|
| `SUPABASE_URL` | `https://vojobcudykchgfiqkkeo.supabase.co` |
| `SUPABASE_PUBLISHABLE_KEY` | Use the `sb_publishable_...` key supplied for TRUE IV |

Enable the variables for the deploy context(s) you are testing (Production, Deploy Previews, Branch deploys). Then trigger a fresh deploy because environment variables are read at build time.

The publishable key is expected to be present in the browser. Database RLS must still protect every table. Do not add a Supabase secret/service-role key here.

## 3. Local `.env` file

Copy `.env.example` to `.env` in the project root. It already contains the TRUE IV Supabase project URL and publishable key. Then run:

```bash
node scripts/build.mjs
```

The output will be generated in `dist/`. The actual `.env` is excluded by `.gitignore`; do not commit it. Netlify uses its dashboard environment variables, not a committed `.env` file.

## 4. Supabase database and Edge Function

The database migration is at:

`supabase/migrations/20261214123000_trueiv_init.sql`

Apply it in Supabase SQL Editor only after checking whether the earlier full schema was already applied. Do not rerun migrations blindly against an active database.

Deploy the server-side booking handler from the project root:

```bash
supabase login
supabase link --project-ref vojobcudykchgfiqkkeo
supabase secrets set ALLOWED_ORIGINS=https://trueivtest.netlify.app
supabase functions deploy submit-appointment-request --no-verify-jwt
```

`SUPABASE_URL` and the project service-role credential are provided by the Supabase Edge Function runtime. If your project uses a newer secret key format, ensure the function's `SUPABASE_SECRET_KEYS` default maps correctly. Never put that key in `.env.example`, Netlify frontend variables, HTML, JavaScript, or GitHub.

For a Netlify deploy-preview URL, add its exact origin to `ALLOWED_ORIGINS` before testing. The Edge Function also allows preview subdomains ending in `--trueivtest.netlify.app`.

## 5. What the test build does

- Loads the catalogue status from `service_categories`, `services`, `wellness_packages`, `consultation_types`, and `booking_interests`.
- Submits consultation requests through the Supabase Edge Function `submit-appointment-request`.
- Stores a pending row in `appointment_requests`. A submitted request is not a confirmed appointment; the clinic must confirm it separately.

## 6. Test checklist

1. Open `https://trueivtest.netlify.app/` and confirm the homepage loads without 404.
2. Confirm the backend status shows catalogue counts.
3. Submit a test request with test contact details and a future sample date/time.
4. Confirm a pending row appears in `public.appointment_requests` with `source = 'website'`.
5. Confirm no `public.appointments` row exists until the clinic confirms it.
6. Remove test personal data after validation.

## 7. Troubleshooting

- **404 after deploy:** check that Netlify is using the repository root as Base directory, `node scripts/build.mjs` as Build command, and `dist` as Publish directory. Verify `dist/index.html` exists in the deploy file explorer.
- **Backend config missing:** add both Netlify variables and redeploy; values are embedded into the generated `dist/supabase-config.js` during build.
- **Catalogue status fails:** verify migration status, RLS public read policies, and that the key is the publishable key for this project.
- **Booking submission fails:** verify the Edge Function is deployed, the exact site origin is allowed, and the schema/seed records exist. Check Supabase Edge Function logs.

## Security / privacy notes

The public form intentionally collects contact and booking-preference data only. Do not collect medical history, diagnoses, medication lists, or sensitive health details through this public enquiry form. Use an appropriately secured clinical intake process. Add bot protection/rate limiting and confirm the clinic privacy notice before public launch.
