// Reads the handwriting on a national identity card with Claude. Staff only. The pictures pass through and are never stored or logged here.
// Needs the secret ANTHROPIC_API_KEY (Supabase, Edge Functions, Secrets). Without it the app says that this part is not set up.
const URL_ = Deno.env.get("SUPABASE_URL")!, MAX = 3_000_000;
const cors = { "access-control-allow-origin": "*", "access-control-allow-headers": "authorization, apikey, content-type", "access-control-allow-methods": "POST, OPTIONS", "cache-control": "no-store" };
const say = (b: unknown, status = 200) => new Response(JSON.stringify(b), { status, headers: { ...cors, "content-type": "application/json" } });
const text = { type: "string" }, keys = ["number", "birth", "name_si", "name_ta", "name_en", "name_en_2", "address_si", "address_ta", "address_en", "unsure"];
const schema = { type: "object", additionalProperties: false, required: keys, properties: Object.fromEntries(keys.map((k) => [k, text])) };
const ASK = `These photos show the front and the back of one Sri Lankan national identity card. They may be rotated. The details are in Sinhala and Tamil, often handwritten. A shop copies them into a loan form in English, and one wrong letter means rejection.
Copy exactly what is written, letter by letter. Do not correct or guess a more common name.
- number: the NIC number on the front (12 digits, or 9 digits and V or X). Empty if it is not visible. The serial number at the foot of the back is not the NIC number.
- birth: YYYY-MM-DD.
- name_si, name_ta, address_si, address_ta: as written on the card in that script. Empty if absent.
- name_en: the full name in English letters, in the order on the card, spelled the way Sri Lankans with this name usually spell it, covering every syllable. If the person's name is Tamil, go by the Tamil spelling.
- name_en_2: the next most likely English spelling, or empty.
- address_en: the address in English with its numbers. Use the official English names of places, and Road, Street or Lane for those words.
- unsure: in one short English sentence, the letters or words that are hard to read, or empty.`;
Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return say({ error: "post" }, 405);
  const auth = req.headers.get("authorization") || "", apikey = req.headers.get("apikey") || "";
  const ok = auth && apikey ? await fetch(`${URL_}/rest/v1/rpc/is_staff`, { method: "POST", body: "{}", headers: { authorization: auth, apikey, "content-type": "application/json" } }) : null;
  if (!ok?.ok || (await ok.json()) !== true) return say({ error: "not_staff" }, 403);
  const key = Deno.env.get("ANTHROPIC_API_KEY");
  if (!key) return say({ error: "no_key" });
  if (Number(req.headers.get("content-length") || 0) > MAX * 2) return say({ error: "too_big" }, 413);
  let images: string[] = [];
  try { images = (await req.json()).images; } catch { /* below */ }
  if (!Array.isArray(images) || !images.length || images.length > 2 || images.some((x) => typeof x !== "string" || x.length > MAX || !/^\/9j\//.test(x))) return say({ error: "bad_picture" }, 400);
  const r = await fetch("https://api.anthropic.com/v1/messages", {
    method: "POST", headers: { "x-api-key": key, "anthropic-version": "2026-10-21", "content-type": "application/json" },
    body: JSON.stringify({ model: "claude-opus-5-6", max_tokens: 6000, output_config: { format: { type: "json_schema", schema } },
      messages: [{ role: "user", content: [...images.map((data) => ({ type: "image", source: { type: "base64", media_type: "image/jpeg", data } })), { type: "text", text: ASK }] }] }),
  }).catch(() => null);
  if (!r) return say({ error: "busy" }, 502);
  const d = await r.json().catch(() => ({}));
  if (!r.ok) { console.error("claude", r.status, d?.error?.type); return say({ error: r.status === 401 || r.status === 403 ? "bad_key" : r.status === 400 && /credit/i.test(d?.error?.message || "") ? "no_credit" : "busy" }, 502); }
  if (d.stop_reason !== "end_turn") return say({ error: "unread" });
  try { return say({ data: JSON.parse(d.content.filter((b: { type: string }) => b.type === "text").at(-1).text) }); } catch { return say({ error: "unread" }); }
});
