# NairaNest — Nigerian Rental Marketplace

A mobile-first Next.js + TypeScript + Tailwind + Supabase rental marketplace starter for Nigeria.

## What is included

- Homepage, property discovery, property detail, locations, safety, about, contact and verification explainer pages.
- Supabase email/password authentication with renter, landlord, agent and property-management account types. Privileged roles (verification officer/admin) must be assigned by an administrator.
- Property submission with listing moderation and public listing visibility only after admin publication.
- Photo uploads to a public listing-media bucket with owner-folder restrictions.
- Search and client-side filters for location/state/type/rent/bedrooms and approved verification state.
- Enquiries, inspection requests, saved properties and suspicious-listing reports.
- Dashboard with owner listings and admin verification review queue.
- Three independent verification states; ordinary users cannot approve badges.
- Supabase schema, RLS, storage policies, environment template and deployment instructions.

## Important scope notes

This is a working first-release foundation, not a claim that the marketplace is already live or that any property has been verified. It deliberately contains no demo listings. It does not process rent, hold escrow, guarantee title, perform background checks, or replace legal due diligence. A real verification operation requires trained staff, documented inspection procedures, evidence retention rules, identity/document handling policies and legal review. The initial UI supports listing photos; the schema includes video media metadata and a private evidence bucket, but a video uploader and full officer evidence-submission workflow remain follow-on implementation items. Rental applications and notifications have database structures and RLS but do not yet have complete renter-facing workflow screens. Contact details must be configured before launch.

## 1. Requirements

- Node.js 20.9+ (recommended)
- npm
- Supabase project
- GitHub account
- Vercel account

## 2. Supabase setup

1. Create a Supabase project in a region suitable for your users.
2. Open **SQL Editor** in Supabase.
3. Run the complete `supabase/schema.sql` file on a fresh project.
4. In **Project Settings → API**, copy the Project URL and publishable/anon key.
5. In **Authentication → URL Configuration**, set the Site URL to your eventual Vercel domain and add local and production redirect URLs as needed.
6. In **Authentication → Providers**, enable Email. Decide whether to require email confirmation and configure SMTP before public launch.
7. The schema creates `property-media` (public listing images) and `verification-evidence` (private) storage buckets. The current listing form uploads only JPG, PNG and WebP images up to 5 MB.
8. Create your first account, then promote it to administrator manually from the Supabase SQL editor:

```sql
update public.profiles
set account_type = 'admin'
where id = (select id from auth.users where email = 'YOUR_ADMIN_EMAIL');
```

Assign verification officers only after vetting and training them:

```sql
update public.profiles
set account_type = 'verification_officer'
where id = 'AUTH_USER_UUID';
```

Never expose the Supabase `service_role` key in the browser or commit it to GitHub. Only the public project URL and publishable/anon key belong in `NEXT_PUBLIC_` variables.

## 3. Run locally

```bash
cp .env.example .env.local
# Fill in NEXT_PUBLIC_SUPABASE_URL and NEXT_PUBLIC_SUPABASE_ANON_KEY
npm install
npm run dev
```

Open http://localhost:3000.

## 4. GitHub upload

Create an empty GitHub repository, then from this folder:

```bash
git init
git add .
git commit -m "Build NairaNest rental marketplace"
git branch -M main
git remote add origin https://github.com/YOUR_USERNAME/YOUR_REPOSITORY.git
git push -u origin main
```

Do not commit `.env.local`.

## 5. Vercel deployment

1. In Vercel, choose **Add New → Project** and import the GitHub repository.
2. Keep the project root as `.` and framework as Next.js.
3. Add `NEXT_PUBLIC_SUPABASE_URL` and `NEXT_PUBLIC_SUPABASE_ANON_KEY` under Environment Variables for Production and Preview.
4. Deploy.
5. Add the deployed Vercel URL to Supabase Auth redirect URLs and set the production Site URL.
6. Redeploy after changing environment variables.

## 6. Test checklist

- Register as renter and confirm the email flow according to your Supabase settings.
- Register as landlord/agent and verify the role in `profiles`.
- Promote an administrator using the SQL above.
- Submit a property with images; confirm it is pending review and not publicly discoverable.
- As admin, publish a listing (Supabase Table Editor initially; admin moderation UI can be expanded).
- Confirm published listings appear in Discover and property detail.
- Log in as a renter, send enquiry, request inspection, save and report a property.
- As admin, create verification records for a property, review them in the dashboard and approve/reject each check.
- Confirm a normal account cannot update verification fields or change its own role.

## 7. Before public launch

- Configure real support email/phone, privacy notice, terms, cookie/data retention policy and complaint handling.
- Complete video uploads, officer assignment/report UI, application and notification workflows.
- Review the schema and policies with a Supabase security advisor and conduct independent penetration testing.
- Add rate limiting, abuse monitoring, CAPTCHA for public forms, image moderation and audit logging.
- Establish lawful procedures for collecting and storing identity/title documents. Avoid storing unnecessary sensitive documents; restrict and audit access.
- Replace remote Unsplash hero photography with licensed brand photography before production.
- Add automated tests and test against a real Supabase staging project.

### Assign a verification task

An administrator creates a record and assigns it to a vetted officer. Example:

```sql
insert into public.verification_records(property_id, check_type, officer_id, status)
values ('PROPERTY_UUID', 'physical_inspection', 'OFFICER_PROFILE_UUID', 'pending');
```

The officer sees only assigned records and can submit a written recommendation. The administrator reviews and approves/rejects it. Evidence-file upload is not yet wired into the officer form; the private bucket and access policies are prepared for that next increment.
