// Supabase Edge Function: delete-account
// "Delete my account" in the app (delete-account.html), for every signed-in person on the website, Android and iPhone.
//   { op: "check" }                                      what the page shows first: athletes, last-admin warning
//   { op: "request", confirm: "DELETE", children, apple_code }   save the request, end every session, block sign-in, send the emails
//   { op: "files", request }                             operator only, with the service key: remove the files of a finished request
// Who is asking always comes from their verified sign-in, never from what the page sends.
// The database part is supabase/2026-12-29-delete-my-account.sql; the operator finishes a request there within 30 days.
// Secrets: RESEND_API_KEY + MSG_FROM_EMAIL (the same ones msg-notify uses), SUPPORT_EMAIL (default apps@warnerlegacyholdings.com),
//          and for Sign in with Apple: APPLE_SIGNIN_KEY_ID, APPLE_TEAM_ID, APPLE_SIGNIN_PRIVATE_KEY.
// Deploy: copy this folder and _shared to volumes/functions on the server.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.4";
import { revokeApple } from "../_shared/apple.ts";

const SUPPORT = Deno.env.get("SUPPORT_EMAIL") || "apps@warnerlegacyholdings.com";
const APP = "VYC Track & Field", BUNDLE = "com.warnerlegacyholdings.vyctrack";
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

async function same(a: string, b: string) {
  const hash = async (s: string) => new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s)));
  const [x, y] = await Promise.all([hash(a), hash(b)]);
  let diff = 0;
  for (let i = 0; i < x.length; i++) diff |= x[i] ^ y[i];
  return diff === 0;
}

async function email(to: string, subject: string, text: string, key: string): Promise<boolean> {
  const api = Deno.env.get("RESEND_API_KEY"), from = Deno.env.get("MSG_FROM_EMAIL");
  if (!api || !from) return false;
  try {
    const r = await fetch("https://api.resend.com/emails", {
      method: "POST",
      headers: { Authorization: `Bearer ${api}`, "Content-Type": "application/json", "Idempotency-Key": key },
      body: JSON.stringify({ from, to: [to], reply_to: SUPPORT, subject, text }),
    });
    await r.body?.cancel();
    return r.ok;
  } catch (_) { return false; }
}

type Check = { email: string; open_request: string | null; children: string[]; last_admin_of: string[]; demo: boolean; request?: string | null; is_new?: boolean };

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "POST only." }, 405);
  try {
    const url = Deno.env.get("SUPABASE_URL")!, service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
    const body = await req.json().catch(() => ({}));
    const admin = createClient(url, service, { auth: { persistSession: false, autoRefreshToken: false } });

    if (body?.op === "files") {
      if (!token || !(await same(token, service))) return json({ error: "Not authorized." }, 401);
      const { data: rows, error } = await admin.from("account_deletion_requests").select("id,files").eq("id", String(body.request ?? "")).eq("status", "finished");
      if (error) return json({ error: error.message }, 500);
      if (!rows?.length) return json({ error: "No finished request with that number." }, 404);
      let removed = 0;
      for (const row of rows as { id: string; files: { bucket: string; name: string }[] }[]) {
        for (const bucket of new Set(row.files.map((f) => f.bucket))) {
          const names = row.files.filter((f) => f.bucket === bucket).map((f) => f.name);
          for (let i = 0; i < names.length; i += 100) {
            const { data, error: e } = await admin.storage.from(bucket).remove(names.slice(i, i + 100));
            if (e) return json({ error: e.message, removed }, 500);   // run it again: files already gone are fine
            removed += data?.length ?? 0;
          }
        }
        await admin.from("account_deletion_requests").update({ files: [], files_deleted_at: new Date().toISOString() }).eq("id", row.id);
      }
      return json({ removed });
    }

    const { data: who } = token ? await admin.auth.getUser(token) : { data: { user: null } };
    const user = who?.user;
    if (!user?.id || !user.email) return json({ error: "Please sign in first." }, 401);

    if (body?.op === "request") {
      if (String(body.confirm ?? "").trim().toUpperCase() !== "DELETE") return json({ error: "Type DELETE to confirm." }, 400);
      const usedApple = ((user.app_metadata?.providers ?? []) as string[]).includes("apple");
      const children = body.children === true;
      const { data, error } = await admin.rpc("account_deletion_start", { p_user: user.id, p_children: children, p_used_apple: usedApple, p_apple_revoked: false });
      if (error) { console.error("delete-account", error.message); return json({ error: "Your request was not saved. Please try again." }, 500); }
      const r = data as Check;
      if (r.demo) return json({ error: "This is a shared demo account, so it can't be deleted." }, 403);
      if (!r.request) return json({ reason: "last_admin", last_admin_of: r.last_admin_of, support: SUPPORT }, 409);

      let revoked = false;
      if (usedApple && typeof body.apple_code === "string") {
        revoked = await revokeApple(body.apple_code, BUNDLE);
        if (revoked) await admin.from("account_deletion_requests").update({ apple_revoked: true }).eq("id", r.request);
      }
      // Out on every device, then no new sign-in while the request is open.
      const out = await admin.auth.admin.signOut(token, "global");
      const ban = await admin.auth.admin.updateUserById(user.id, { ban_duration: "87600h" });
      if (out.error || ban.error) console.error("delete-account sign-out", out.error?.message, ban.error?.message);

      let emailed = false;
      if (r.is_new) {
        const due = new Date(Date.now() + 30 * 864e5).toLocaleDateString("en-US", { month: "long", day: "numeric", year: "numeric", timeZone: "America/Los_Angeles" });
        emailed = await email(r.email, `${APP}: we received your request to delete your account`,
          `We received your request to delete your ${APP} account (${r.email}).\n\n` +
          `You are signed out and your alerts are off. We will finish by ${due}.\n\n` +
          (children ? "You also asked us to delete your child's records, including any birth document you uploaded.\n\n" : "Your child's registration stays with the league because you did not ask us to delete it.\n\n") +
          `If this wasn't you, or you changed your mind, reply to this email or write to ${SUPPORT} right away.\n\nRequest number: ${r.request}`, "del-" + r.request);
        await email(SUPPORT, `${APP}: delete account request, finish by ${due}`,
          `Request: ${r.request}\nAccount: ${r.email}\nDelete the child's records too: ${children ? "YES" : "no"}\n` +
          `Used Sign in with Apple: ${usedApple ? (revoked ? "yes, ended with Apple" : "yes, NOT ended with Apple") : "no"}\n` +
          `Signed out everywhere: ${out.error ? "NO, check" : "yes"}. Sign-in blocked: ${ban.error ? "NO, check" : "yes"}. Confirmation emailed: ${emailed ? "yes" : "NO"}\n\n` +
          `To finish, follow the steps at the top of supabase/2026-12-29-delete-my-account.sql: look at the list first, then confirm.`, "del-note-" + r.request);
      }
      return json({ ok: true, request: r.request, emailed, already: !r.is_new });
    }

    const { data, error } = await admin.rpc("account_deletion_check", { p_user: user.id });
    if (error) { console.error("delete-account", error.message); return json({ error: "Could not load your account. Please try again." }, 500); }
    const c = data as Check;
    return json({ email: c.email, children: c.children, last_admin_of: c.last_admin_of, demo: c.demo, open: !!c.open_request, support: SUPPORT,
      uses_apple: ((user.app_metadata?.providers ?? []) as string[]).includes("apple") });
  } catch (e) {
    console.error("delete-account", (e as Error)?.message || e);
    return json({ error: "Something went wrong. Please try again." }, 500);
  }
});
