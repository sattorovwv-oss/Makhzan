// Supabase Edge Function: neural text-to-speech via Microsoft Azure Speech.
//
// Same neural voices as Microsoft Edge (ru-RU-DmitryNeural, ru-RU-SvetlanaNeural,
// en-US-AndrewNeural, en-US-AriaNeural) through the official API.
// Azure free tier F0: 500 000 characters / month.
//
// Setup:
//   1. Azure portal → Create "Speech service" (pricing tier F0) → Keys and Endpoint
//   2. supabase secrets set AZURE_SPEECH_KEY=<key> AZURE_SPEECH_REGION=<region, e.g. westeurope>
//   3. supabase functions deploy tts --no-verify-jwt
//
// Request:  POST { "text": "...", "voice": "ru-RU-DmitryNeural" }
// Response: audio/mpeg (24 kHz, 48 kbps mono MP3)

const VOICES: Record<string, string> = {
  "ru-RU-DmitryNeural": "ru-RU",
  "ru-RU-SvetlanaNeural": "ru-RU",
  "en-US-AndrewNeural": "en-US",
  "en-US-AriaNeural": "en-US",
};
const MAX_CHARS = 800;

const escape = (s: string) =>
  s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;").replace(/'/g, "&apos;");

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

Deno.serve(async (req) => {
  if (req.method !== "POST") return json(405, { error: "POST only" });

  // Only our app (it sends the project's publishable key) may call this.
  const apikey = req.headers.get("apikey") ?? "";
  const allowed = [Deno.env.get("SUPABASE_ANON_KEY"), Deno.env.get("SUPABASE_PUBLISHABLE_KEY"), Deno.env.get("APP_PUBLISHABLE_KEY")]
    .filter(Boolean);
  if (allowed.length && !allowed.includes(apikey)) return json(401, { error: "unauthorized" });

  const key = Deno.env.get("AZURE_SPEECH_KEY");
  const region = Deno.env.get("AZURE_SPEECH_REGION");
  if (!key || !region) return json(503, { error: "AZURE_SPEECH_KEY / AZURE_SPEECH_REGION not set" });

  let text = "", voice = "";
  try {
    ({ text, voice } = await req.json());
  } catch {
    return json(400, { error: "bad json" });
  }
  const locale = VOICES[voice];
  if (!locale) return json(400, { error: "unknown voice" });
  text = String(text ?? "").trim().slice(0, MAX_CHARS);
  if (!text) return json(400, { error: "empty text" });

  const ssml =
    `<speak version='1.0' xml:lang='${locale}'><voice xml:lang='${locale}' name='${voice}'>${escape(text)}</voice></speak>`;
  const r = await fetch(`https://${region}.tts.speech.microsoft.com/cognitiveservices/v1`, {
    method: "POST",
    headers: {
      "Ocp-Apim-Subscription-Key": key,
      "Content-Type": "application/ssml+xml",
      "X-Microsoft-OutputFormat": "audio-24khz-48kbitrate-mono-mp3",
      "User-Agent": "makhzan-tts",
    },
    body: ssml,
  });
  if (!r.ok) return json(r.status, { error: `azure ${r.status}`, detail: await r.text() });
  return new Response(r.body, {
    headers: { "Content-Type": "audio/mpeg", "Cache-Control": "public, max-age=604800" },
  });
});
