// Supabase Edge Function: call-notify
// Sends the "this event is being called" app notification to every family supposed to be at that meet.
// Call Room calls it right after a clerk marks a call Made:   { schedule_id, call_idx }
// Meet Day Staging calls it right after sending a call:        { stage_call_id }   (anyone who can stage)
// Call Room alerts need public.can_upload_results; staging alerts need public.can_stage_meet. Each call alerts once
// (meet_call_alerts is unique per event + call). Who gets it: public.meet_families; who is entered: entries.
// Uses the same notification keys and parent devices as Team Messenger (msg_push_subs), so a parent turns this on in
// Team Messenger -> My alerts -> app notifications.
// Deploy: copy this folder to /opt/avtc/stack/volumes/functions/call-notify on the server (see server-move/call-alerts-db.ps1).
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.4";
import webpush from "npm:web-push@3.6.7";
import { type Alert, appleAlertsReady, isAppleRow, sendApple } from "../_shared/apple.ts";

const APP_URL = (Deno.env.get("APP_URL") || "https://vycregistration.avyouthathletics.org").replace(/\/$/, "");
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

type Sub = { endpoint: string; p256dh: string; auth: string };
type Target = { email: string; athletes: string[]; division_athletes: string[]; push: Sub[] | null };

const vapidReady = (() => {
  const pub = Deno.env.get("VAPID_PUBLIC_KEY"), priv = Deno.env.get("VAPID_PRIVATE_KEY"), subject = Deno.env.get("VAPID_SUBJECT");
  if (!pub || !priv || !subject) return false;
  try { webpush.setVapidDetails(subject, pub, priv); return true; } catch (_) { return false; }
})();

const names = (a: string[]) => a.length <= 1 ? (a[0] || "Your athlete") : a.slice(0, -1).join(", ") + " and " + a[a.length - 1];
// Every family at the meet gets every call; the words depend on whether it is their athlete's event.
const bodyFor = (t: Target, what: string, report: string) => {
  if (t.athletes?.length) return `${names(t.athletes)} — ${what}. ${report}`;
  const d = t.division_athletes || [];
  if (d.length) return `${what} is being called. If ${names(d)} ${d.length > 1 ? "are" : "is"} in it, ${report.charAt(0).toLowerCase()}${report.slice(1)}`;
  return `${what} is being called.`;
};
const fmt = (iso: string) => new Date(iso).toLocaleTimeString("en-US", { timeZone: "America/Los_Angeles", hour: "numeric", minute: "2-digit" });

async function sendPush(alert: Alert, s: Sub): Promise<"ok" | "gone" | "fail"> {
  if (isAppleRow(s)) return await sendApple(s, alert, 15 * 60);   // the iPhone app
  if (!vapidReady) return "fail";
  try {
    await webpush.sendNotification({ endpoint: s.endpoint, keys: { p256dh: s.p256dh, auth: s.auth } }, JSON.stringify(alert), { TTL: 15 * 60, urgency: "high" });
    return "ok";
  } catch (e) {
    const code = (e as { statusCode?: number })?.statusCode;
    return code === 404 || code === 410 ? "gone" : "fail";
  }
}

// Send one notification per parent to every device they have turned on.
async function deliver(admin: ReturnType<typeof createClient>, targets: Target[], msg: (t: Target) => Alert) {
  let devices = 0, failed = 0, noDevice = 0;
  await Promise.all(targets.map(async (t) => {
    const subs = t.push || [];
    if (!subs.length) { noDevice++; return; }
    const alert = msg(t);
    for (const s of subs) {
      const r = await sendPush(alert, s);
      if (r === "ok") devices++; else failed++;
      if (r !== "fail") { try { await admin.rpc("msg_push_result", { p_endpoint: s.endpoint, p_ok: r === "ok" }); } catch (_) { /* fine */ } }
    }
  }));
  return { devices, failed, noDevice };
}

// A call made from Meet Day Staging (stage_calls). Alerts once per race / flight and call level.
const LEVELS = ["", "1st call", "2nd call", "Final call"];
async function stagingCall(url: string, caller: ReturnType<typeof createClient>, id: string) {
  const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
  const { data: c } = await admin.from("stage_calls").select("id,meet_id,title,level,ev_nos,alerted_at").eq("id", id).maybeSingle();
  const { data: ok } = c ? await caller.rpc("can_stage_meet", { p_meet: c.meet_id }) : { data: false };
  if (!c || !ok) return json({ error: "Only the people staging this meet can send its call alerts." }, 403);
  if (!vapidReady && !appleAlertsReady()) return json({ error: "Notification keys are not set on the server." }, 500);
  // look first: a call sent before anyone is entered must not use up this event's one alert
  const { data: targets, error: e2 } = await admin.rpc("stage_call_targets", { p_call: id });
  if (e2) return json({ error: e2.message }, 500);
  if (!targets?.length) return json({ sent: false, reason: "nobody_to_alert" });
  const { data: claimed, error: e1 } = await admin.from("stage_calls").update({ alerted_at: new Date().toISOString() }).eq("id", id).is("alerted_at", null).select("id");
  if (e1 || !claimed?.length) return json({ sent: false, reason: !e1 || (e1 as { code?: string }).code === "23505" ? "already_sent" : e1.message });
  const list = (targets || []) as Target[];
  const { devices, failed, noDevice } = await deliver(admin, list, (t) => ({
    title: `${LEVELS[c.level]}: ${c.title}`,
    body: bodyFor(t, `Event ${c.ev_nos.join(" and ")}, ${c.title}`, "Report to the staging area."),
    url: `${APP_URL}/parent.html`,
    tag: `vyc-stage-${id}`,
  }));
  await admin.from("stage_calls").update({ parents: list.length, devices, failed }).eq("id", id);
  return json({ sent: true, parents: list.length, devices, failed, parents_without_alerts: noDevice });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const url = Deno.env.get("SUPABASE_URL")!, authHeader = req.headers.get("Authorization") ?? "";
    const caller = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, { global: { headers: { Authorization: authHeader } } });
    const { schedule_id, call_idx, stage_call_id } = await req.json().catch(() => ({}));
    if (typeof stage_call_id === "string") return await stagingCall(url, caller, stage_call_id);
    if (!schedule_id || !Number.isInteger(call_idx)) return json({ error: "Which event and call?" }, 400);
    const { data: ok } = await caller.rpc("can_upload_results");
    if (!ok) return json({ error: "Only admins, team admins and timers can send call alerts." }, 403);
    if (!vapidReady && !appleAlertsReady()) return json({ error: "Notification keys are not set on the server." }, 500);

    const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
    const { data: ev, error: e1 } = await admin.from("meet_schedule").select("id,meet_id,name,start_at,meet_event_id,scheme_id").eq("id", schedule_id).maybeSingle();
    if (e1 || !ev) return json({ error: "Event not found." }, 404);
    const { data: mark } = await admin.from("meet_call_marks").select("state").eq("schedule_id", schedule_id).eq("call_idx", call_idx).maybeSingle();
    if (!mark || mark.state !== "made") return json({ sent: false, reason: "not_made" });
    const { data: sc } = ev.scheme_id ? await admin.from("call_schemes").select("calls").eq("id", ev.scheme_id).maybeSingle() : { data: null };
    const call = (sc?.calls || [])[call_idx];
    if (!call) return json({ sent: false, reason: "no_such_call" });
    if (call.notify === false) return json({ sent: false, reason: "alerts_off_for_call" });

    // claim this call first: a second tap, a second device or Undo + Made again can't alert twice
    const who = (await caller.auth.getUser()).data.user?.email ?? null;
    const { error: e2 } = await admin.from("meet_call_alerts").insert({ meet_id: ev.meet_id, schedule_id, call_idx, sent_by: who });
    if (e2) return json({ sent: false, reason: (e2 as { code?: string }).code === "23505" ? "already_sent" : e2.message });

    const { data: targets, error: e3 } = await admin.rpc("call_notify_targets", { p_schedule: schedule_id });
    if (e3) return json({ error: e3.message }, 500);

    const { devices, failed, noDevice } = await deliver(admin, (targets || []) as Target[], (t) => ({
      title: `${call.label}: ${ev.name}`,
      body: bodyFor(t, ev.name, ev.start_at ? `It starts ${fmt(ev.start_at)}.` : "Report to the staging area."),
      url: `${APP_URL}/parent.html`,
      tag: `vyc-call-${schedule_id}-${call_idx}`,
    }));
    const parents = (targets || []).length;
    await admin.from("meet_call_alerts").update({ parents, devices, failed }).eq("schedule_id", schedule_id).eq("call_idx", call_idx);
    return json({ sent: true, parents, devices, failed, parents_without_alerts: noDevice });
  } catch (e) {
    return json({ error: String((e as Error)?.message || e) }, 500);
  }
});
