-- TRUE IV | Initial Supabase schema
-- Project: vojobcudykchgfiqkkeo
-- Apply ONCE only, after confirming these objects are not already installed.
-- Website bookings are pending requests. This migration does not provide live slot availability.
begin;

create extension if not exists pgcrypto;

create or replace function public.trueiv_set_updated_at()
returns trigger language plpgsql set search_path = public
as $$ begin new.updated_at = now(); return new; end; $$;

create table if not exists public.service_categories (
  slug text primary key, name text not null, description text,
  display_order smallint not null default 0, is_active boolean not null default true,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);

create table if not exists public.services (
  id uuid primary key default gen_random_uuid(), slug text not null unique,
  category_slug text not null references public.service_categories(slug) on update cascade on delete restrict,
  name text not null, card_summary text not null, service_focus text not null,
  visit_components jsonb not null default '[]'::jsonb,
  is_listed boolean not null default true, display_order smallint not null default 0,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  constraint services_components_array check (jsonb_typeof(visit_components) = 'array')
);

insert into public.service_categories (slug,name,description,display_order) values
('calm-balance','Calm & Balance','Consultation-led conversations about stress, rest and everyday balance.',1),
('skin-beauty','Skin & Beauty','Skin and radiance-related wellness conversations with realistic expectations.',2),
('metabolic-wellness','Metabolic Wellness','Wellness conversations alongside nutrition, activity and lifestyle support.',3),
('immune-nutrient-wellness','Immune & Nutrient Wellness','Nutritional-status discussions without infection-prevention promises.',4),
('hydration-recovery','Hydration & Recovery','Hydration and recovery enquiries, subject to clinical assessment.',5),
('cellular-wellness','Cellular Wellness','A cellular-wellness concept requiring precise, evidence-based wording.',6),
('energy-performance','Energy & Performance','Conversations about fatigue, energy and daily routine.',7)
on conflict (slug) do update set name=excluded.name, description=excluded.description, display_order=excluded.display_order, updated_at=now();

insert into public.services (slug,category_slug,name,card_summary,service_focus,visit_components,display_order) values
('stress-reset','calm-balance','Stress Reset','A consultation-led wellness option to discuss stress, rest and everyday balance.','Discuss stressors, sleep, hydration and personal wellbeing goals. No mood or relaxation outcome is guaranteed.',jsonb_build_array('Health and lifestyle conversation','Review of medicines, allergies and relevant health history','Practitioner suitability assessment','Explanation of options, risks and alternatives','Monitoring and follow-up guidance'),1),
('radiant-glamour','skin-beauty','Radiant Glamour','A skin and radiance-themed consultation with realistic expectations.','Discuss skin-related goals and whether any proposed treatment is suitable.',jsonb_build_array('Skin and wellness goals discussion','Review of history, medicines and allergies','Clinical review of any proposed plan','Evidence, uncertainty and risk discussion','Aftercare and follow-up'),2),
('lean-metabolism-support','metabolic-wellness','Lean Metabolism Support','A metabolic-wellness conversation alongside evidence-based lifestyle support.','Discuss weight-related goals and appropriate next steps. IV therapy is not a stand-alone fat-loss treatment.',jsonb_build_array('Health history and goal setting','Measurements or tests only when indicated','Nutrition and activity support or referral','Review of whether any infusion is justified','Progress review'),3),
('super-immune-shield','immune-nutrient-wellness','Super Immune Shield','An immune- and nutrient-wellness discussion without promises to prevent or treat infection.','Review nutritional status and the reason for seeking support; decisions require clinical assessment.',jsonb_build_array('Symptom and health history review','Assessment for possible deficiency or medical issue','Tests when clinically indicated','Clinician-led suitability decision','Follow-up and safety advice'),4),
('hangover-relief','hydration-recovery','Hangover Relief','A recovery-themed menu concept; final scope requires clinical confirmation.','Discuss symptoms and hydration concerns. Severe symptoms or possible alcohol poisoning require urgent medical care.',jsonb_build_array('Symptom and hydration assessment','Review of history, medicines and allergies','Referral or treatment decision by practitioner','Safety and follow-up guidance'),5),
('deep-detox','cellular-wellness','Deep Detox','A cellular-wellness concept requiring a precise, evidence-based definition.','Clarify the concern and explain established evidence, uncertainty and appropriate evaluation.',jsonb_build_array('Health and medicine review','Discussion of presenting concern','Review of proposed ingredients and interactions','Alternative options and risks','Follow-up or referral'),6),
('clean-energy-boost','energy-performance','Clean Energy Boost','An energy-themed consultation to discuss fatigue, routine and appropriate support.','Explore possible causes of low energy. Persistent or unexplained fatigue needs proper evaluation.',jsonb_build_array('Energy, sleep and lifestyle conversation','Review of history, medicines and allergies','Investigations or referral when indicated','Clinical suitability review','Follow-up plan'),7)
on conflict (slug) do update set category_slug=excluded.category_slug, name=excluded.name, card_summary=excluded.card_summary, service_focus=excluded.service_focus, visit_components=excluded.visit_components, display_order=excluded.display_order, updated_at=now();

create table if not exists public.service_clinical_reviews (
  service_id uuid primary key references public.services(id) on delete cascade,
  review_status text not null default 'pending' check (review_status in ('pending','approved','needs_revision','not_approved')),
  internal_review_note text not null, last_reviewed_by uuid references auth.users(id) on delete set null,
  last_reviewed_at timestamptz, updated_at timestamptz not null default now()
);
insert into public.service_clinical_reviews (service_id,review_status,internal_review_note)
select s.id,v.review_status,v.note from (values
('stress-reset','pending','Validate ingredients, medicines, indications, compatibility, doses, contraindications and protocol before use or publication.'),
('radiant-glamour','pending','Validate vitamin C/G6PD-related references, proposed indication, screening and dose thresholds.'),
('lean-metabolism-support','pending','Validate source ingredient terminology and do not position IV as stand-alone fat-loss treatment.'),
('super-immune-shield','pending','Validate nutrient selection and doses. Do not advertise infection prevention or immunity treatment claims.'),
('hangover-relief','needs_revision','Source placed iron-related claims under this service; correct this category mismatch before launch.'),
('deep-detox','pending','Specialist review required for methylene blue references, interactions, contraindications, regulatory status and evidence.'),
('clean-energy-boost','pending','Specialist review required for methylene blue references; do not promise cognitive or energy outcomes.')
) as v(slug,review_status,note) join public.services s on s.slug=v.slug
on conflict (service_id) do update set review_status=excluded.review_status, internal_review_note=excluded.internal_review_note, updated_at=now();

create table if not exists public.wellness_packages (
  id uuid primary key default gen_random_uuid(), slug text not null unique,
  name text not null, category_label text not null, card_summary text not null,
  suggested_components jsonb not null default '[]'::jsonb, pack_logic text not null,
  is_listed boolean not null default true, price_amount numeric(10,2),
  currency_code char(3) not null default 'INR', included_visits smallint,
  display_order smallint not null default 0, created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint package_price_nonnegative check (price_amount is null or price_amount >= 0),
  constraint package_visits_positive check (included_visits is null or included_visits > 0)
);

insert into public.wellness_packages (slug,name,category_label,card_summary,suggested_components,pack_logic,display_order) values
('super-human','Super Human','Energy & Performance','A structured conversation about energy, focus and day-to-day wellbeing.',jsonb_build_array('Personal intake and goal discussion','Review of sleep, nutrition, activity and health history','Tests only when clinically indicated','Review of suitable options','Aftercare and progress check-in'),'Individual assessment; no instant energy or performance promise.',1),
('lets-go-slim','Let''s Go Slim','Metabolic Wellness','A wellness pathway for evidence-based weight and metabolic-health support.',jsonb_build_array('Health history and goal setting','Baseline measures when appropriate and consented','Nutrition and movement support or referral','Medical review of possible causes and options','Progress review'),'Not a validated weight-loss treatment. Do not promise kilograms lost or market IV as a fat-burning shortcut.',2),
('stress-free-life','Stress Free Life','Calm & Balance','A pathway to discuss stress, sleep, routine and everyday balance.',jsonb_build_array('Stress, sleep and lifestyle conversation','Review of history and medicines','Practical lifestyle guidance or referral','Review of Stress Reset suitability','Follow-up'),'Does not replace assessment or treatment for anxiety, depression, sleep disorders or other medical conditions.',3),
('wedding-time','Wedding Time','Pre-event Wellness','A pre-event wellness journey with realistic skin, hydration and energy goals.',jsonb_build_array('Pre-event consultation','Discussion of skin, hydration and energy goals','Medical history and suitability review','Review of suitable options','Aftercare and realistic expectations'),'No guaranteed glow or skin-lightening outcome; avoid unreviewed procedures close to the event.',4)
on conflict (slug) do update set name=excluded.name, category_label=excluded.category_label, card_summary=excluded.card_summary, suggested_components=excluded.suggested_components, pack_logic=excluded.pack_logic, display_order=excluded.display_order, updated_at=now();

create table if not exists public.package_clinical_reviews (
  package_id uuid primary key references public.wellness_packages(id) on delete cascade,
  review_status text not null default 'pending' check (review_status in ('pending','approved','needs_revision','not_approved')),
  internal_review_note text not null, last_reviewed_by uuid references auth.users(id) on delete set null,
  last_reviewed_at timestamptz, updated_at timestamptz not null default now()
);
insert into public.package_clinical_reviews (package_id,review_status,internal_review_note)
select p.id,'pending',v.note from (values
('super-human','Confirm the approved pathway, eligibility, visit count, pricing and clinical content.'),
('lets-go-slim','Requires evidence-based oversight; do not promise weight loss or market as a fat-burning shortcut.'),
('stress-free-life','Must not be positioned as treatment for anxiety, depression or insomnia.'),
('wedding-time','Confirm suitability, timeline and aftercare; do not promise glow or skin-lightening results.')
) as v(slug,note) join public.wellness_packages p on p.slug=v.slug
on conflict (package_id) do update set internal_review_note=excluded.internal_review_note, updated_at=now();

create table if not exists public.consultation_types (
  id uuid primary key default gen_random_uuid(), slug text not null unique, label text not null,
  duration_minutes smallint not null check (duration_minutes between 5 and 240),
  is_active boolean not null default true, display_order smallint not null default 0,
  created_at timestamptz not null default now()
);
insert into public.consultation_types (slug,label,duration_minutes,display_order) values
('initial-clinical-consultation','Initial Clinical Consultation',30,1),
('follow-up-consultation','Follow-up Consultation',15,2)
on conflict (slug) do update set label=excluded.label,duration_minutes=excluded.duration_minutes,display_order=excluded.display_order;

create table if not exists public.booking_interests (
  id uuid primary key default gen_random_uuid(), label text not null unique,
  interest_type text not null check (interest_type in ('general','service','package','other')),
  service_id uuid references public.services(id) on update cascade on delete restrict,
  package_id uuid references public.wellness_packages(id) on update cascade on delete restrict,
  is_active boolean not null default true, display_order smallint not null default 0,
  created_at timestamptz not null default now(),
  constraint booking_interest_target check (
    (interest_type='service' and service_id is not null and package_id is null) or
    (interest_type='package' and package_id is not null and service_id is null) or
    (interest_type in ('general','other') and service_id is null and package_id is null))
);
with interest_seed(label,kind,service_slug,package_slug,display_order) as (values
('General wellness / vitality','general',null::text,null::text,1),
('Stress Reset','service','stress-reset',null::text,2),
('Radiant Glamour','service','radiant-glamour',null::text,3),
('Lean Metabolism Support','service','lean-metabolism-support',null::text,4),
('Super Immune Shield','service','super-immune-shield',null::text,5),
('Hangover Relief','service','hangover-relief',null::text,6),
('Deep Detox','service','deep-detox',null::text,7),
('Clean Energy Boost','service','clean-energy-boost',null::text,8),
('Super Human pack','package',null::text,'super-human',9),
('Let''s Go Slim pack','package',null::text,'lets-go-slim',10),
('Stress Free Life pack','package',null::text,'stress-free-life',11),
('Wedding Time pack','package',null::text,'wedding-time',12),
('Other / unsure','other',null::text,null::text,13))
insert into public.booking_interests(label,interest_type,service_id,package_id,display_order)
select i.label,i.kind,s.id,p.id,i.display_order from interest_seed i
left join public.services s on s.slug=i.service_slug
left join public.wellness_packages p on p.slug=i.package_slug
on conflict(label) do update set interest_type=excluded.interest_type,service_id=excluded.service_id,package_id=excluded.package_id,display_order=excluded.display_order;

create table if not exists public.appointment_requests (
  id uuid primary key default gen_random_uuid(),
  request_number bigint generated by default as identity unique,
  first_name text not null check (char_length(trim(first_name)) between 1 and 100),
  last_name text not null check (char_length(trim(last_name)) between 1 and 100),
  phone text not null check (char_length(trim(phone)) between 8 and 25),
  email text not null check (char_length(trim(email)) <= 254 and position('@' in email) > 1),
  consultation_type_id uuid not null references public.consultation_types(id) on update cascade on delete restrict,
  booking_interest_id uuid not null references public.booking_interests(id) on update cascade on delete restrict,
  preferred_date date not null, preferred_time time not null, timezone text not null default 'Asia/Kolkata',
  contact_consent boolean not null default false check (contact_consent=true),
  contact_consent_text text not null, contact_consent_at timestamptz not null,
  status text not null default 'pending' check (status in ('pending','contacted','accepted','declined','cancelled','converted_to_appointment')),
  source text not null default 'website' check (source in ('website','phone','walk_in','referral','campaign','other')),
  created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table if not exists public.appointment_request_private_notes (
  appointment_request_id uuid primary key references public.appointment_requests(id) on delete cascade,
  notes text not null check (char_length(notes)<=5000),
  created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table if not exists public.appointment_request_events (
  id uuid primary key default gen_random_uuid(),
  appointment_request_id uuid not null references public.appointment_requests(id) on delete cascade,
  old_status text, new_status text not null, changed_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);
create table if not exists public.appointments (
  id uuid primary key default gen_random_uuid(),
  appointment_request_id uuid not null unique references public.appointment_requests(id) on delete restrict,
  starts_at timestamptz not null, ends_at timestamptz not null,
  status text not null default 'confirmed' check (status in ('scheduled','confirmed','completed','cancelled','no_show')),
  confirmed_by uuid references auth.users(id) on delete set null, confirmed_at timestamptz not null default now(),
  internal_note text, created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  constraint appointments_positive_duration check (ends_at>starts_at),
  constraint appointments_no_overlap exclude using gist (tstzrange(starts_at,ends_at,'[)') with &&) where (status in ('scheduled','confirmed'))
);
create table if not exists public.clinic_availability_rules (
  id uuid primary key default gen_random_uuid(), weekday smallint not null check (weekday between 0 and 6),
  opens_at time not null, closes_at time not null, slot_interval_minutes smallint not null default 30 check (slot_interval_minutes between 5 and 240),
  effective_from date, effective_until date, is_active boolean not null default true,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  constraint availability_time_check check (closes_at>opens_at),
  constraint availability_dates_check check (effective_until is null or effective_from is null or effective_until>=effective_from)
);
create table if not exists public.clinic_closures (
  id uuid primary key default gen_random_uuid(), closure_date date not null unique, reason text,
  created_at timestamptz not null default now()
);
create table if not exists public.staff_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null, role text not null check (role in ('administrator','front_desk','clinician','nurse','pharmacist','operations')),
  is_active boolean not null default true, created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);

create or replace function public.trueiv_current_staff_role()
returns text language sql stable security definer set search_path=public
as $$ select role from public.staff_profiles where user_id=auth.uid() and is_active=true limit 1; $$;

create index if not exists idx_services_category_order on public.services(category_slug,display_order) where is_listed=true;
create index if not exists idx_packages_order on public.wellness_packages(display_order) where is_listed=true;
create index if not exists idx_requests_status_created on public.appointment_requests(status,created_at desc);
create index if not exists idx_requests_preferred on public.appointment_requests(preferred_date,preferred_time);

do $$ declare t text; begin
  foreach t in array array['service_categories','services','service_clinical_reviews','wellness_packages','package_clinical_reviews','appointment_requests','appointment_request_private_notes','appointments','clinic_availability_rules','staff_profiles'] loop
    execute format('drop trigger if exists %I on public.%I', 'trg_'||t||'_updated_at', t);
    execute format('create trigger %I before update on public.%I for each row execute function public.trueiv_set_updated_at()', 'trg_'||t||'_updated_at', t);
  end loop;
end $$;

create or replace function public.trueiv_log_request_status_change()
returns trigger language plpgsql security definer set search_path=public
as $$ begin
  if old.status is distinct from new.status then
    insert into public.appointment_request_events(appointment_request_id,old_status,new_status,changed_by)
    values(new.id,old.status,new.status,auth.uid());
  end if;
  return new;
end; $$;
drop trigger if exists trg_request_status_event on public.appointment_requests;
create trigger trg_request_status_event after update of status on public.appointment_requests
for each row execute function public.trueiv_log_request_status_change();

alter table public.service_categories enable row level security;
alter table public.services enable row level security;
alter table public.service_clinical_reviews enable row level security;
alter table public.wellness_packages enable row level security;
alter table public.package_clinical_reviews enable row level security;
alter table public.consultation_types enable row level security;
alter table public.booking_interests enable row level security;
alter table public.appointment_requests enable row level security;
alter table public.appointment_request_private_notes enable row level security;
alter table public.appointment_request_events enable row level security;
alter table public.appointments enable row level security;
alter table public.clinic_availability_rules enable row level security;
alter table public.clinic_closures enable row level security;
alter table public.staff_profiles enable row level security;

drop policy if exists service_categories_public_read on public.service_categories;
create policy service_categories_public_read on public.service_categories for select to anon,authenticated using(is_active=true);
drop policy if exists services_public_read on public.services;
create policy services_public_read on public.services for select to anon,authenticated using(is_listed=true);
drop policy if exists packages_public_read on public.wellness_packages;
create policy packages_public_read on public.wellness_packages for select to anon,authenticated using(is_listed=true);
drop policy if exists consultation_types_public_read on public.consultation_types;
create policy consultation_types_public_read on public.consultation_types for select to anon,authenticated using(is_active=true);
drop policy if exists booking_interests_public_read on public.booking_interests;
create policy booking_interests_public_read on public.booking_interests for select to anon,authenticated using(is_active=true);

drop policy if exists service_reviews_staff on public.service_clinical_reviews;
create policy service_reviews_staff on public.service_clinical_reviews for all to authenticated
using(public.trueiv_current_staff_role() in ('administrator','clinician'))
with check(public.trueiv_current_staff_role() in ('administrator','clinician'));
drop policy if exists package_reviews_staff on public.package_clinical_reviews;
create policy package_reviews_staff on public.package_clinical_reviews for all to authenticated
using(public.trueiv_current_staff_role() in ('administrator','clinician'))
with check(public.trueiv_current_staff_role() in ('administrator','clinician'));
drop policy if exists staff_profiles_self_read on public.staff_profiles;
create policy staff_profiles_self_read on public.staff_profiles for select to authenticated
using(user_id=auth.uid() or public.trueiv_current_staff_role()='administrator');
drop policy if exists requests_staff_read on public.appointment_requests;
create policy requests_staff_read on public.appointment_requests for select to authenticated
using(public.trueiv_current_staff_role() in ('administrator','front_desk','clinician'));
drop policy if exists requests_staff_update on public.appointment_requests;
create policy requests_staff_update on public.appointment_requests for update to authenticated
using(public.trueiv_current_staff_role() in ('administrator','front_desk','clinician'))
with check(public.trueiv_current_staff_role() in ('administrator','front_desk','clinician'));
drop policy if exists private_notes_clinical on public.appointment_request_private_notes;
create policy private_notes_clinical on public.appointment_request_private_notes for all to authenticated
using(public.trueiv_current_staff_role() in ('administrator','clinician'))
with check(public.trueiv_current_staff_role() in ('administrator','clinician'));
drop policy if exists request_events_staff_read on public.appointment_request_events;
create policy request_events_staff_read on public.appointment_request_events for select to authenticated
using(public.trueiv_current_staff_role() in ('administrator','front_desk','clinician'));
drop policy if exists appointments_staff_read on public.appointments;
create policy appointments_staff_read on public.appointments for select to authenticated
using(public.trueiv_current_staff_role() in ('administrator','front_desk','clinician'));
drop policy if exists appointments_staff_insert on public.appointments;
create policy appointments_staff_insert on public.appointments for insert to authenticated
with check(public.trueiv_current_staff_role() in ('administrator','front_desk'));
drop policy if exists appointments_staff_update on public.appointments;
create policy appointments_staff_update on public.appointments for update to authenticated
using(public.trueiv_current_staff_role() in ('administrator','front_desk'))
with check(public.trueiv_current_staff_role() in ('administrator','front_desk'));
drop policy if exists availability_staff_all on public.clinic_availability_rules;
create policy availability_staff_all on public.clinic_availability_rules for all to authenticated
using(public.trueiv_current_staff_role() in ('administrator','front_desk'))
with check(public.trueiv_current_staff_role() in ('administrator','front_desk'));
drop policy if exists closures_staff_all on public.clinic_closures;
create policy closures_staff_all on public.clinic_closures for all to authenticated
using(public.trueiv_current_staff_role() in ('administrator','front_desk'))
with check(public.trueiv_current_staff_role() in ('administrator','front_desk'));

grant usage on schema public to anon,authenticated,service_role;
revoke all on public.appointment_requests,public.appointment_request_private_notes,public.appointment_request_events,public.appointments,public.clinic_availability_rules,public.clinic_closures,public.staff_profiles,public.service_clinical_reviews,public.package_clinical_reviews from anon;
revoke all on public.service_categories,public.services,public.wellness_packages,public.consultation_types,public.booking_interests from anon,authenticated;
grant select on public.service_categories,public.services,public.wellness_packages,public.consultation_types,public.booking_interests to anon,authenticated;
revoke all on public.staff_profiles,public.service_clinical_reviews,public.package_clinical_reviews,public.appointment_requests,public.appointment_request_private_notes,public.appointment_request_events,public.appointments,public.clinic_availability_rules,public.clinic_closures from anon,authenticated;
grant select on public.staff_profiles,public.appointment_requests,public.appointment_request_events,public.appointments to authenticated;
grant update(status) on public.appointment_requests to authenticated;
grant select,insert,update on public.appointment_request_private_notes,public.service_clinical_reviews,public.package_clinical_reviews to authenticated;
grant select,insert,update,delete on public.clinic_availability_rules,public.clinic_closures to authenticated;
grant insert,update on public.appointments to authenticated;
grant all privileges on public.service_categories,public.services,public.service_clinical_reviews,public.wellness_packages,public.package_clinical_reviews,public.consultation_types,public.booking_interests,public.appointment_requests,public.appointment_request_private_notes,public.appointment_request_events,public.appointments,public.clinic_availability_rules,public.clinic_closures,public.staff_profiles to service_role;
grant usage,select on sequence public.appointment_requests_request_number_seq to service_role;
revoke all on function public.trueiv_current_staff_role() from public,anon;
grant execute on function public.trueiv_current_staff_role() to authenticated,service_role;

notify pgrst,'reload schema';
commit;

-- Do not use the wellness concepts as approved treatment protocols. Complete clinician/pharmacist review before offering or advertising any service.
