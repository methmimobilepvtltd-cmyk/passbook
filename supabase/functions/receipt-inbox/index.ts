// Receives one bank receipt from an iPhone Shortcut and keeps it in the private "inbox"
// bucket until that phone's app opens it. The last part of the address is the phone's own key.
const URL_ = Deno.env.get("SUPABASE_URL")!, KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const MAX = 8 * 1024 * 1024;
const say = (text: string, status = 200) =>
  new Response(text, { status, headers: { "content-type": "text/plain; charset=utf-8", "cache-control": "no-store" } });
const kind = (b: Uint8Array) => {
  const s = String.fromCharCode(...b.slice(0, 12));
  if (s.startsWith("%PDF")) return "application/pdf";
  if (b[0] === 0xff && b[1] === 0xd8) return "image/jpeg";
  if (s.startsWith("\x89PNG")) return "image/png";
  if (s.startsWith("RIFF") && s.slice(8) === "WEBP") return "image/webp";
  if (s.slice(4, 8) === "ftyp") return "image/heic";
  return "";
};
Deno.serve(async (req) => {
  if (req.method !== "POST") return say("Methmi Pay: send a receipt with POST.", 405);
  const key = new URL(req.url).pathname.split("/").pop() || "";
  if (!/^[0-9a-f]{32}$/.test(key)) return say("Methmi Pay: this link is not valid. Make a new one in the app.", 403);
  if (Number(req.headers.get("content-length") || 0) > MAX + 100000) return say("Methmi Pay: the file is too big.", 413);
  const digest = new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(key)));
  const hash = [...digest].map((x) => x.toString(16).padStart(2, "0")).join("");
  const auth = { apikey: KEY, authorization: `Bearer ${KEY}` };
  const known = await fetch(`${URL_}/rest/v1/share_keys?select=hash&hash=eq.${hash}`, { headers: auth });
  if (!known.ok) { console.error("keys", known.status, await known.text()); return say("Methmi Pay: try again in a moment.", 503); }
  if (!(await known.json()).length) return say("Methmi Pay: this link is not valid. Make a new one in the app.", 403);
  let body: Uint8Array;
  if (/multipart\/form-data/i.test(req.headers.get("content-type") || "")) {
    const f = [...(await req.formData()).values()].find((v) => v instanceof File) as File | undefined;
    body = new Uint8Array(f ? await f.arrayBuffer() : 0);
  } else body = new Uint8Array(await req.arrayBuffer());
  if (body.length > MAX) return say("Methmi Pay: the file is too big.", 413);
  const type = kind(body);
  if (!type) return say("Methmi Pay: this is not a picture or a PDF.", 415);
  const put = await fetch(`${URL_}/storage/v1/object/inbox/${hash}`, { method: "POST", body, headers: { ...auth, "content-type": type, "x-upsert": "true", "cache-control": "no-store" } });
  if (!put.ok) { console.error("put", put.status, await put.text()); return say("Methmi Pay: could not send. Try again.", 502); }
  return say("Receipt sent. Now open Methmi Pay.");
});
