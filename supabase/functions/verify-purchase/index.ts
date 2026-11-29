// Supabase Edge Function: verify a Google Play subscription and set is_pro.
//
// Deploy:   supabase functions deploy verify-purchase
// Secrets:  supabase secrets set GOOGLE_SERVICE_ACCOUNT_JSON="$(cat service-account.json)" \
//                               ANDROID_PACKAGE_NAME=tj.makhzan.makhzan
// The service account needs "View financial data / Manage orders" access in
// Play Console → Users and permissions.
//
// Request (from the app, with the user's JWT):
//   { productId: string, purchaseToken: string }
// Response: { ok: true, is_pro: true, expires: ISO } or an error.

import { createClient } from "jsr:@supabase/supabase-js@2";

const PKG = Deno.env.get("ANDROID_PACKAGE_NAME") ?? "tj.makhzan.makhzan";

async function googleAccessToken(): Promise<string> {
  const sa = JSON.parse(Deno.env.get("GOOGLE_SERVICE_ACCOUNT_JSON")!);
  const now = Math.floor(Date.now() / 1000);
  const enc = (o: unknown) =>
    btoa(JSON.stringify(o)).replace(/=+$/, "").replace(/\+/g, "-").replace(/\//g, "_");
  const header = enc({ alg: "RS256", typ: "JWT" });
  const claim = enc({
    iss: sa.client_email,
    scope: "https://www.googleapis.com/auth/androidpublisher",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  });
  const pem = sa.private_key.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const key = await crypto.subtle.importKey(
    "pkcs8",
    Uint8Array.from(atob(pem), (c) => c.charCodeAt(0)),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const sig = new Uint8Array(
    await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(`${header}.${claim}`)),
  );
  const jwt = `${header}.${claim}.${
    btoa(String.fromCharCode(...sig)).replace(/=+$/, "").replace(/\+/g, "-").replace(/\//g, "_")
  }`;
  const r = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: `grant_type=urn:ietf:params:oauth:grant-type:jwt-bearer&assertion=${jwt}`,
  });
  return (await r.json()).access_token;
}

Deno.serve(async (req) => {
  try {
    const auth = req.headers.get("Authorization") ?? "";
    const url = Deno.env.get("SUPABASE_URL")!;
    const userClient = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, {
      global: { headers: { Authorization: auth } },
    });
    const { data: { user } } = await userClient.auth.getUser();
    if (!user) return new Response(JSON.stringify({ error: "unauthorized" }), { status: 401 });

    const { purchaseToken } = await req.json();
    if (!purchaseToken) return new Response(JSON.stringify({ error: "no token" }), { status: 400 });

    const token = await googleAccessToken();
    const g = await fetch(
      `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${PKG}/purchases/subscriptionsv2/tokens/${purchaseToken}`,
      { headers: { Authorization: `Bearer ${token}` } },
    );
    const sub = await g.json();
    const active = ["SUBSCRIPTION_STATE_ACTIVE", "SUBSCRIPTION_STATE_IN_GRACE_PERIOD"].includes(sub.subscriptionState);
    const expires = sub.lineItems?.[0]?.expiryTime ?? null;
    if (!active) return new Response(JSON.stringify({ ok: false, state: sub.subscriptionState }), { status: 402 });

    const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
    await admin.from("profiles").upsert({ id: user.id, is_pro: true, pro_until: expires });
    return new Response(JSON.stringify({ ok: true, is_pro: true, expires }), {
      headers: { "Content-Type": "application/json" },
    });
  } catch (e) {
    return new Response(JSON.stringify({ error: String(e) }), { status: 500 });
  }
});
