// Apple: alerts to the iPhone app (APNs), and ending Sign in with Apple when someone deletes their account.
// Alerts need APNS_KEY_ID, APNS_TEAM_ID, APNS_PRIVATE_KEY (the .p8 text, or base64 of it) and APNS_TOPIC (the app's bundle id).
// Sign-in ending needs APPLE_SIGNIN_KEY_ID, APPLE_TEAM_ID and APPLE_SIGNIN_PRIVATE_KEY. Without them nothing is sent and
// nothing breaks: an iPhone row then counts as "not delivered", so the email still goes out.

export type Sub = { endpoint: string; p256dh: string; auth: string };
export type Alert = { title: string; body: string; url: string; tag: string };
export type Sent = "ok" | "gone" | "fail";
type Env = (name: string) => string | undefined;
const env: Env = (n) => Deno.env.get(n);

// The only address an iPhone row may hold. Anything else is never contacted.
const DEVICE = /^https:\/\/api\.push\.apple\.com\/3\/device\/([0-9a-f]{64,200})$/;
const HOSTS = { production: "https://api.push.apple.com", sandbox: "https://api.sandbox.push.apple.com" };

// iPhone app rows (saved with p256dh = "apns"). Safari's own web alerts use web.push.apple.com and stay with web push.
export const isAppleRow = (s: Sub) => s.p256dh === "apns" || /^https:\/\/api\.([a-z]+\.)?push\.apple\.com/i.test(s.endpoint);

export const appleAlertsReady = (get: Env = env) => ["APNS_KEY_ID", "APNS_TEAM_ID", "APNS_PRIVATE_KEY", "APNS_TOPIC"].every((n) => !!get(n));

const b64url = (b: Uint8Array | string) => {
  const bytes = typeof b === "string" ? new TextEncoder().encode(b) : b;
  let s = ""; for (const x of bytes) s += String.fromCharCode(x);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
};

// The .p8 text (real or written-out line breaks), or base64 of it.
export function keyBytes(raw: string): Uint8Array {
  let t = raw.trim().replace(/\\n/g, "\n");
  if (!t.includes("BEGIN")) { const d = atob(t.replace(/\s+/g, "")); if (d.includes("BEGIN")) t = d; }
  return Uint8Array.from(atob(t.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "")), (c) => c.charCodeAt(0));
}

export async function signToken(p8: string, kid: string, claims: Record<string, unknown>): Promise<string> {
  const key = await crypto.subtle.importKey("pkcs8", keyBytes(p8) as BufferSource, { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const head = b64url(JSON.stringify({ alg: "ES256", kid })) + "." + b64url(JSON.stringify(claims));
  const sig = await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, new TextEncoder().encode(head));
  return head + "." + b64url(new Uint8Array(sig));
}

// Apple wants one token reused for 20 to 60 minutes, not a new one per alert.
let cached: { id: string; at: number; token: Promise<string> } | null = null;
const REUSE_MS = 40 * 60 * 1000;
function apnsToken(get: Env): Promise<string> {
  const id = get("APNS_KEY_ID") + "/" + get("APNS_TEAM_ID"), now = Date.now();
  if (!cached || cached.id !== id || now - cached.at > REUSE_MS) {
    const token = signToken(get("APNS_PRIVATE_KEY")!, get("APNS_KEY_ID")!, { iss: get("APNS_TEAM_ID"), iat: Math.floor(now / 1000) });
    cached = { id, at: now, token };
    token.catch(() => { cached = null; });
  }
  return cached.token;
}

// One alert to one iPhone. "gone" = the phone no longer has the app (drop the row), "fail" = keep it and try next time.
// fetch talks HTTP/2 to Apple by itself. `test` is only for the unit test, never filled from a request or a setting.
export async function sendApple(s: Sub, a: Alert, ttlSeconds: number, test?: { fetch?: typeof fetch; hosts?: typeof HOSTS; env?: Env }): Promise<Sent> {
  const get = test?.env ?? env, device = DEVICE.exec(s.endpoint)?.[1];
  if (!device || !appleAlertsReady(get)) return "fail";
  const host = (test?.hosts ?? HOSTS)[s.auth === "sandbox" ? "sandbox" : "production"];
  const body = JSON.stringify({ aps: { alert: { title: a.title, body: a.body }, sound: "default", "thread-id": a.tag }, url: a.url });
  try {
    for (let attempt = 0; attempt < 2; attempt++) {
      const r = await (test?.fetch ?? fetch)(`${host}/3/device/${device}`, {
        method: "POST", body, redirect: "error", signal: AbortSignal.timeout(10_000),
        headers: {
          authorization: "bearer " + await apnsToken(get), "content-type": "application/json", "apns-topic": get("APNS_TOPIC")!,
          "apns-push-type": "alert", "apns-priority": "10", "apns-expiration": String(Math.floor(Date.now() / 1000) + ttlSeconds),
        },
      });
      const reason = r.ok ? (await r.body?.cancel(), "") : String((await r.json().catch(() => ({})))?.reason ?? "");
      if (r.ok) return "ok";
      if (r.status === 410 || (r.status === 400 && (reason === "BadDeviceToken" || reason === "DeviceTokenNotForTopic"))) return "gone";
      if (r.status === 403 && reason === "ExpiredProviderToken" && attempt === 0) { cached = null; continue; }
      console.error("apple alert", r.status, reason);
      return "fail";
    }
  } catch (e) { console.error("apple alert", (e as Error)?.message || e); }
  return "fail";
}

// Someone who used Sign in with Apple is leaving: trade the fresh code for a token and cancel it. True when Apple agreed.
export async function revokeApple(code: string, bundleId: string, test?: { fetch?: typeof fetch; base?: string; env?: Env }): Promise<boolean> {
  const get = test?.env ?? env, f = test?.fetch ?? fetch, base = test?.base ?? "https://appleid.apple.com";
  const kid = get("APPLE_SIGNIN_KEY_ID"), team = get("APPLE_TEAM_ID"), p8 = get("APPLE_SIGNIN_PRIVATE_KEY");
  if (!code || !kid || !team || !p8) return false;
  try {
    const now = Math.floor(Date.now() / 1000);
    const secret = await signToken(p8, kid, { iss: team, iat: now, exp: now + 300, aud: "https://appleid.apple.com", sub: bundleId });
    const post = (path: string, fields: Record<string, string>) => f(base + path, {
      method: "POST", signal: AbortSignal.timeout(10_000), headers: { "content-type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({ client_id: bundleId, client_secret: secret, ...fields }).toString(),
    });
    const r = await post("/auth/token", { code, grant_type: "authorization_code" });
    const t = await r.json().catch(() => ({}));
    if (!r.ok || !(t.refresh_token || t.access_token)) { console.error("apple sign-in token", r.status, t?.error); return false; }
    const kind = t.refresh_token ? "refresh_token" : "access_token";
    const done = await post("/auth/revoke", { token: t[kind], token_type_hint: kind });
    await done.body?.cancel();
    if (!done.ok) console.error("apple sign-in revoke", done.status);
    return done.ok;
  } catch (e) { console.error("apple sign-in revoke", (e as Error)?.message || e); return false; }
}
