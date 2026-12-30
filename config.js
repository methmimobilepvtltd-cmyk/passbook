// Fill in the first two lines from Supabase > Project Settings > API Keys.
// Use the "Publishable" (or "anon") key. NEVER put a "secret" / "service_role" key here.
window.PASSBOOK_CONFIG = {
  SUPABASE_URL: "https://hebiiknrrvbyvrnxlork.supabase.co",   // example: "https://abcdefgh.supabase.co"
  SUPABASE_KEY: "sb_publishable_-V9SFDrtMxebrumZzi5PCg_av-gxf4r",   // example: "sb_publishable_..."
  // Web address printed inside the QR codes. Leave empty to use the address the
  // app is opened from. Decide this BEFORE printing stickers: if the address
  // changes later, stickers already printed stop working.
  PUBLIC_URL: ""
};
