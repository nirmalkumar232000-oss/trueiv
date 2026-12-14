import { createClient } from "npm:@supabase/supabase-js@2";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const secretKeyMap = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") ?? "{}");
const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? secretKeyMap.default;
if (!SERVICE_ROLE_KEY) throw new Error("Missing Supabase secret key in Edge Function environment.");
const CONSENT_TEXT = "I agree to be contacted about this appointment request and understand this is not a treatment confirmation.";
const DEFAULT_ALLOWED_ORIGINS = [
  "https://trueivtest.netlify.app",
  "http://localhost:8888",
  "http://127.0.0.1:8888",
];

const supabase = createClient(SUPABASE_URL, SERVICE_ROLE_KEY, {
  auth: { persistSession: false, autoRefreshToken: false },
});

function originAllowed(origin: string | null): boolean {
  if (!origin) return false;
  const configured = (Deno.env.get("ALLOWED_ORIGINS") ?? "")
    .split(",").map((value) => value.trim()).filter(Boolean);
  if ([...DEFAULT_ALLOWED_ORIGINS, ...configured].includes(origin)) return true;
  // Allow Netlify deploy-preview URLs for this specific site only.
  return /^https:\/\/[a-z0-9-]+--trueivtest\.netlify\.app$/i.test(origin);
}

function corsHeaders(origin: string) {
  return {
    "Access-Control-Allow-Origin": origin,
    "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Access-Control-Max-Age": "86400",
    "Vary": "Origin",
    "Cache-Control": "no-store",
    "X-Content-Type-Options": "nosniff",
    "Content-Type": "application/json",
  };
}

function json(status: number, body: Record<string, unknown>, origin: string) {
  return new Response(JSON.stringify(body), { status, headers: corsHeaders(origin) });
}

function validDate(value: unknown): value is string {
  if (typeof value !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(value)) return false;
  const date = new Date(`${value}T00:00:00.000Z`);
  return !Number.isNaN(date.valueOf()) && date.toISOString().slice(0, 10) === value;
}

function validTime(value: unknown): value is string {
  return typeof value === "string" && /^([01]\d|2[0-3]):[0-5]\d:00$/.test(value);
}

function cleanText(value: unknown, max: number): string {
  return typeof value === "string" ? value.trim().slice(0, max) : "";
}

Deno.serve(async (request) => {
  const origin = request.headers.get("origin");
  if (!originAllowed(origin)) {
    return new Response(JSON.stringify({ error: "Origin not allowed." }), {
      status: 403,
      headers: { "Content-Type": "application/json", "Vary": "Origin" },
    });
  }
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders(origin!) });
  }
  if (request.method !== "POST") {
    return json(405, { error: "Method not allowed." }, origin!);
  }

  const contentLength = Number(request.headers.get("content-length") ?? "0");
  if (contentLength > 12_000) return json(413, { error: "Request is too large." }, origin!);

  let body: Record<string, unknown>;
  try {
    const parsed: unknown = await request.json();
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
      return json(400, { error: "Request body must be a JSON object." }, origin!);
    }
    body = parsed as Record<string, unknown>;
  } catch {
    return json(400, { error: "Invalid JSON body." }, origin!);
  }

  // Simple honeypot field. Real visitors leave it empty.
  if (cleanText(body.website, 200)) return json(200, { ok: true }, origin!);

  const firstName = cleanText(body.first_name, 100);
  const lastName = cleanText(body.last_name, 100);
  const phone = cleanText(body.phone, 25);
  const email = cleanText(body.email, 254).toLowerCase();
  const consultationLabel = cleanText(body.consultation_label, 100);
  const interestLabel = cleanText(body.interest_label, 100);
  const preferredDate = body.preferred_date;
  const preferredTime = body.preferred_time;
  const timezone = cleanText(body.timezone, 64) || "Asia/Kolkata";
  const consent = body.contact_consent === true;

  const phoneDigits = phone.replace(/\D/g, "");
  if (!firstName || !lastName || phoneDigits.length < 8 || phoneDigits.length > 15 ||
      !/^\S+@\S+\.\S+$/.test(email) || !consent ||
      !validDate(preferredDate) || !validTime(preferredTime)) {
    return json(422, { error: "Please check your name, phone, email, consent, preferred date and time." }, origin!);
  }

  const allowedConsultations = ["Initial Clinical Consultation", "Follow-up Consultation"];
  if (!allowedConsultations.includes(consultationLabel)) {
    return json(422, { error: "Invalid consultation type." }, origin!);
  }

  const { data: consultation, error: consultationError } = await supabase
    .from("consultation_types")
    .select("id")
    .eq("label", consultationLabel)
    .eq("is_active", true)
    .maybeSingle();
  if (consultationError || !consultation) {
    console.error("Consultation lookup failed:", consultationError);
    return json(503, { error: "Consultation options are not available. Confirm the database schema has been applied." }, origin!);
  }

  const { data: interest, error: interestError } = await supabase
    .from("booking_interests")
    .select("id")
    .eq("label", interestLabel)
    .eq("is_active", true)
    .maybeSingle();
  if (interestError || !interest) {
    console.error("Booking interest lookup failed:", interestError);
    return json(422, { error: "Please select a valid service or package interest." }, origin!);
  }

  const { data: saved, error: insertError } = await supabase
    .from("appointment_requests")
    .insert({
      first_name: firstName,
      last_name: lastName,
      phone,
      email,
      consultation_type_id: consultation.id,
      booking_interest_id: interest.id,
      preferred_date: preferredDate,
      preferred_time: preferredTime,
      timezone,
      contact_consent: true,
      contact_consent_text: CONSENT_TEXT,
      contact_consent_at: new Date().toISOString(),
      source: "website",
      status: "pending",
    })
    .select("id, request_number, status")
    .single();

  if (insertError || !saved) {
    console.error("Appointment request insert failed:", insertError);
    return json(500, { error: "We could not save your request. Please try again later." }, origin!);
  }

  return json(201, {
    ok: true,
    request_id: saved.id,
    request_number: saved.request_number,
    status: saved.status,
  }, origin!);
});
