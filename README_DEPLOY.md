# TRUE IV — Netlify + Supabase deployment

This repository contains the TRUE IV one-page website, a small Node build script, and the Supabase booking-request Edge Function. Netlify should publish only the generated `dist/` folder.

## 1. Netlify build settings

The repository is intended to deploy from its root on the `main` branch. The committed `netlify.toml` sets:

- Base directory: repository root (leave blank in the Netlify UI).
- Build command: `node scripts/build.mjs`.
- Publish directory: `dist`.
- Node version: 20.

Do not set the publish directory to the repository root. The build must generate `dist/index.html` and `dist/supabase-config.js`.

After a commit reaches the connected branch, Netlify should start a deploy automatically when Git-based continuous deployment is enabled. Check the deploy log and Deploy File Explorer for both generated files.

## 2. Netlify environment variables

In Netlify → Project configuration → Environment variables, set the following for the deploy contexts you use (Production, Deploy Previews and Branch deploys):

| Name | Value |
|---|---|
| `SUPABASE_URL` | `https://vojobcudykchgfiqkkeo.supabase.co` |
| `SUPABASE_PUBLISHABLE_KEY` | The TRUE IV `sb_publishable_...` key |

Trigger a new deploy after changing environment variables. Netlify's build environment does not automatically load a `.env` file committed to the repository.

The publishable key is designed for browser use. RLS must protect the database. Never put a Supabase secret key, service-role key, database password, or `sb_secret_...` value in Netlify frontend variables, `.env.example`, HTML, JavaScript, or GitHub.

## 3. Local build

For a local build:

1. Copy `.env.example` to `.env` in the repository root.
2. Run:

```bash
node scripts/build.mjs
```

The generated site appears in `dist/`. The `.gitignore` excludes `.env`, `.env.*`, `dist/`, `node_modules/` and Netlify local state. Keep the real `.env` file out of GitHub.

## 4. Supabase setup status

The website calls the Edge Function:

`supabase/functions/submit-appointment-request/index.ts`

The function is configured for a public browser request with origin validation, input validation, consent validation and a honeypot. It uses the Supabase Edge Function runtime's server-side secret environment; no service-role credential belongs in the browser.

Deploy it from the repository root after linking the correct Supabase project:

```bash
supabase login
supabase link --project-ref vojobcudykchgfiqkkeo
supabase secrets set ALLOWED_ORIGINS=https://trueivtest.netlify.app
supabase functions deploy submit-appointment-request
```

The function has `verify_jwt = false` in `supabase/config.toml`; this is intentional because the public website form does not have a logged-in patient session. The function still validates the request server-side. Add any additional exact preview origins to `ALLOWED_ORIGINS` if needed.

**The initial database migration is now in the repository** at `supabase/migrations/20261214123000_trueiv_init.sql`. It creates the catalogue, booking-request, staff-access, clinical-review, appointment and availability tables, along with seed data and RLS policies. Before applying it, check the existing Supabase project: if the earlier TRUE IV schema was already installed manually or from a previous SQL package, do not blindly run this migration again. Compare the live schema and migration history first, then reconcile the migration state or apply only the genuinely missing changes. A migration file being present in GitHub does not mean it has been applied to Supabase.

## 5. Booking behaviour and limits

- The form submits a consultation *request*; the selected date and time are preferences, not confirmed availability.
- The Edge Function creates a pending row in `appointment_requests`; it does not create a confirmed appointment.
- Clinic staff must contact the visitor and confirm availability separately.
- No live availability calendar, patient portal or staff dashboard is included in this deployment.

The website form should collect only the minimum contact and booking-preference details. Do not request diagnoses, medical history, allergies or medication lists through this public enquiry form. Collect clinical information later through an appropriately secured clinical intake process.

## 6. Pre-launch checklist

1. Confirm Netlify build settings and environment variables.
2. Confirm the database migration has been reviewed and applied once.
3. Deploy the Edge Function and check its logs.
4. Test the public catalogue health check.
5. Submit a test enquiry using fake contact details and confirm a pending request is stored.
6. Confirm a test enquiry does not automatically create an appointment.
7. Remove test data after validation.
8. Add rate limiting or CAPTCHA, verify the privacy notice and consent wording, and complete clinical review of all service/package content before public launch.

## 7. Troubleshooting

- **404:** verify the Netlify base directory is blank, build command is `node scripts/build.mjs`, and publish directory is `dist`. Confirm `dist/index.html` exists in the deploy file explorer.
- **Supabase configuration missing:** confirm both frontend environment variables are set for the active deploy context and redeploy.
- **Catalogue health check fails:** confirm the migration exists and has been applied, RLS read policies are active, and the publishable key belongs to this Supabase project.
- **Booking request fails:** confirm the Edge Function is deployed, the website origin is allowed, the database objects/seeds exist, and the Supabase function logs show no runtime error.

## 8. Clinical content status

The service and wellness-pack names are menu concepts, not approved treatment protocols. Ingredient selection, dose, formulation, compatibility, contraindications, patient eligibility, pricing and public claims require documented clinical and pharmacy review before any service is offered or advertised. In particular, do not treat the current website descriptions or package inclusions as fixed infusion formulations.
