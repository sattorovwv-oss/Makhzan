// Supabase Edge Function `tts`: neural speech through ElevenLabs with a
// Supabase Storage cache (each sentence is generated only once, ever).
//
// The app sends:  POST { "text": "...", "voice": "<app voice id>" }
//   app voice ids: ru-RU-DmitryNeural / en-US-AndrewNeural  → male
//                  ru-RU-SvetlanaNeural / en-US-AriaNeural  → female
// Response: audio/mpeg on success. Any ElevenLabs error (401 no key / quota,
// 429 rate limit, …) is passed through as a non-200 status so the app falls
// back to the device voice (flutter_tts) automatically.
//
// Setup (once):
//   supabase secrets set ELEVENLABS_API_KEY=<key>
//   supabase functions deploy tts --no-verify-jwt
// The public bucket `tts-cache` is created automatically on first use.

import { createClient } from "jsr:@supabase/supabase-js@2";

const MODEL = "eleven_flash_v2_5";
const SPEED = "1.0"; // playback speed is applied on the device, audio stays 1.0×
const OUTPUT = "mp3_44100_64";
const BUCKET = "tts-cache";
const MAX_CHARS = 800;

// Preferred multilingual premade voices; if one is unavailable on the
// account, the first voice of the right gender from /v1/voices is used.
const PREFERRED = { male: "onwK4e9ZLuTAKqWW03F9" /* Daniel */, female: "EXAVITQu4vr4xnSDxMaL" /* Sarah */ };
const APP_VOICES: Record<string, "male" | "female"> = {
  "ru-RU-DmitryNeural": "male",
  "en-US-AndrewNeural": "male",
  "ru-RU-SvetlanaNeural": "female",
  "en-US-AriaNeural": "female",
};

// Tajik → Russian-voice phonetic normalisation (audio only; idempotent — the
// app already normalises, this keeps the function safe for any client).
const TJ: Record<string, string> = {
  "ғ": "г", "Ғ": "Г", "қ": "к", "Қ": "К", "ҳ": "х", "Ҳ": "Х",
  "ҷ": "дж", "Ҷ": "Дж", "ӯ": "у", "Ӯ": "У", "ӣ": "и", "Ӣ": "И",
};
const normalizeTajik = (t: string) => t.replace(/[ғҒқҚҳҲҷҶӯӮӣӢ]/g, (c) => TJ[c] ?? c);

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

async function sha256(s: string): Promise<string> {
  const d = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
  auth: { persistSession: false },
});

let bucketReady = false;
async function ensureBucket() {
  if (bucketReady) return;
  const { error } = await admin.storage.createBucket(BUCKET, { public: true, allowedMimeTypes: ["audio/mpeg"] });
  if (error && !/exist/i.test(error.message)) console.warn("createBucket:", error.message);
  bucketReady = true;
}

// Resolved ElevenLabs voice per gender (cached for the life of the instance).
const resolved: Partial<Record<"male" | "female", string>> = {};
async function voiceId(gender: "male" | "female", key: string): Promise<string> {
  if (resolved[gender]) return resolved[gender]!;
  const preferred = PREFERRED[gender];
  const r = await fetch(`https://api.elevenlabs.io/v1/voices/${preferred}`, { headers: { "xi-api-key": key } });
  if (r.ok) return (resolved[gender] = preferred);
  // Fallback: first available voice of that gender.
  const list = await fetch("https://api.elevenlabs.io/v1/voices", { headers: { "xi-api-key": key } });
  if (list.ok) {
    const { voices } = await list.json();
    const v = (voices ?? []).find((x: any) => (x.labels?.gender ?? "").toLowerCase() === gender) ?? voices?.[0];
    if (v?.voice_id) return (resolved[gender] = v.voice_id);
  }
  return preferred;
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return json(405, { error: "POST only" });

  // Only the app (it sends the project's publishable key) may call this.
  const apikey = req.headers.get("apikey") ?? "";
  const allowed = [Deno.env.get("SUPABASE_ANON_KEY"), Deno.env.get("SUPABASE_PUBLISHABLE_KEY"), Deno.env.get("APP_PUBLISHABLE_KEY")]
    .filter(Boolean);
  if (allowed.length && !allowed.includes(apikey)) return json(401, { error: "unauthorized" });

  let text = "", voice = "";
  try {
    ({ text, voice } = await req.json());
  } catch {
    return json(400, { error: "bad json" });
  }
  const gender = APP_VOICES[voice];
  if (!gender) return json(400, { error: "unknown voice" });
  text = normalizeTajik(String(text ?? "").trim()).slice(0, MAX_CHARS);
  if (!text) return json(400, { error: "empty text" });

  const key = Deno.env.get("ELEVENLABS_API_KEY");
  if (!key) return json(503, { error: "ELEVENLABS_API_KEY not set" });

  const vid = await voiceId(gender, key);
  const file = `${await sha256(vid + SPEED + text)}.mp3`;

  // 1) Cache hit → no ElevenLabs credits spent.
  await ensureBucket();
  const cached = await admin.storage.from(BUCKET).download(file);
  if (cached.data && cached.data.size > 200) {
    return new Response(cached.data, {
      headers: { "Content-Type": "audio/mpeg", "Cache-Control": "public, max-age=31536000", "X-TTS-Cache": "hit" },
    });
  }

  // 2) Generate with ElevenLabs.
  const latin = (text.match(/[A-Za-z]/g) ?? []).length;
  const cyr = (text.match(/[А-Яа-яЁё]/g) ?? []).length;
  const r = await fetch(`https://api.elevenlabs.io/v1/text-to-speech/${vid}?output_format=${OUTPUT}`, {
    method: "POST",
    headers: { "xi-api-key": key, "Content-Type": "application/json", Accept: "audio/mpeg" },
    body: JSON.stringify({
      text,
      model_id: MODEL,
      language_code: latin > cyr ? "en" : "ru",
      voice_settings: { stability: 0.5, similarity_boost: 0.75, speed: Number(SPEED) },
    }),
  });
  if (!r.ok) {
    // 401 (bad key / quota exhausted), 429 (rate limit) … → app uses flutter_tts.
    const detail = await r.text();
    console.warn("elevenlabs", r.status, detail.slice(0, 300));
    return json(r.status, { error: `elevenlabs ${r.status}`, detail: detail.slice(0, 300) });
  }
  const audio = new Uint8Array(await r.arrayBuffer());

  // 3) Save to the cache (best effort) and return.
  const up = await admin.storage.from(BUCKET).upload(file, audio, { contentType: "audio/mpeg", upsert: true });
  if (up.error) console.warn("cache upload:", up.error.message);
  return new Response(audio, {
    headers: { "Content-Type": "audio/mpeg", "Cache-Control": "public, max-age=31536000", "X-TTS-Cache": "miss" },
  });
});
