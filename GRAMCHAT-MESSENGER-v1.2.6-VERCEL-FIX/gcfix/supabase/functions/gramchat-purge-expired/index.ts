import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const cors = { "Content-Type": "application/json" };
Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("Method not allowed", { status: 405 });
  const expected = Deno.env.get("CRON_SECRET") ?? "";
  if (!expected || req.headers.get("x-cron-secret") !== expected) {
    return new Response("Unauthorized", { status: 401 });
  }

  const url = Deno.env.get("SUPABASE_URL")!;
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  if (!url || !serviceKey) return Response.json({ error: "Missing server secrets" }, { status: 500, headers: cors });
  const db = createClient(url, serviceKey, { auth: { persistSession: false } });
  const cutoff = new Date(Date.now() - 24 * 60 * 60 * 1000).toISOString();
  const stats = { messagesDeleted: 0, callsDeleted: 0, statusesDeleted: 0, storageObjectsDeleted: 0, waitingForReceipts: 0, errors: [] as string[] };

  const storagePath = (value: string | null) => {
    if (!value) return null;
    try {
      const u = new URL(value);
      const marker = "/storage/v1/object/public/media/";
      const i = u.pathname.indexOf(marker);
      if (i < 0) return null;
      return decodeURIComponent(u.pathname.slice(i + marker.length));
    } catch { return null; }
  };
  const removeMedia = async (urls: (string | null)[]) => {
    const paths = [...new Set(urls.map(storagePath).filter((x): x is string => !!x))];
    if (!paths.length) return true;
    const { error } = await db.storage.from("media").remove(paths);
    if (error) { stats.errors.push("Storage: " + error.message); return false; }
    stats.storageObjectsDeleted += paths.length;
    return true;
  };

  // Messages: delete only after all participants have saved a local copy.
  const { data: messages, error: mErr } = await db.from("messages")
    .select("id,sender_id,recipient_id,group_id,media_url,created_at,expires_at")
    .not("expires_at", "is", null).lte("expires_at", new Date().toISOString()).limit(500);
  if (mErr) stats.errors.push("Messages read: " + mErr.message);
  for (const m of messages ?? []) {
    let expectedUsers: string[] = [m.sender_id];
    if (m.recipient_id) expectedUsers.push(m.recipient_id);
    if (m.group_id) {
      const { data: members, error } = await db.from("group_members").select("user_id")
        .eq("group_id", m.group_id).in("role", ["owner", "admin", "member"]);
      if (error) { stats.errors.push("Group members: " + error.message); continue; }
      expectedUsers = [...new Set([...expectedUsers, ...(members ?? []).map(x => x.user_id)])];
    }
    const { data: receipts, error: rErr } = await db.from("gramchat_message_receipts")
      .select("user_id").eq("message_id", m.id).not("local_saved_at", "is", null);
    if (rErr) { stats.errors.push("Message receipts: " + rErr.message); continue; }
    const saved = new Set((receipts ?? []).map(x => x.user_id));
    if (!expectedUsers.every(id => saved.has(id))) { stats.waitingForReceipts++; continue; }
    if (!(await removeMedia([m.media_url]))) continue;
    const { error } = await db.from("messages").delete().eq("id", m.id);
    if (error) stats.errors.push("Message delete: " + error.message); else stats.messagesDeleted++;
  }

  // Calls: each participant must have cached their own call history.
  const { data: calls, error: cErr } = await db.from("calls").select("id,caller,callee,created_at").lte("created_at", cutoff).limit(500);
  if (cErr) stats.errors.push("Calls read: " + cErr.message);
  for (const c of calls ?? []) {
    const ids = [...new Set([c.caller, c.callee].filter(Boolean))];
    const { data: receipts, error } = await db.from("gramchat_call_receipts").select("user_id").eq("call_id", c.id);
    if (error) { stats.errors.push("Call receipts: " + error.message); continue; }
    const saved = new Set((receipts ?? []).map(x => x.user_id));
    if (!ids.every(id => saved.has(id))) { stats.waitingForReceipts++; continue; }
    const { error: delErr } = await db.from("calls").delete().eq("id", c.id);
    if (delErr) stats.errors.push("Call delete: " + delErr.message); else stats.callsDeleted++;
  }

  // Statuses expire after 24h. Their media object is removed before the row.
  const { data: statuses, error: sErr } = await db.from("statuses").select("id,media_url,expires_at")
    .lte("expires_at", new Date().toISOString()).limit(500);
  if (sErr) stats.errors.push("Statuses read: " + sErr.message);
  for (const s of statuses ?? []) {
    if (!(await removeMedia([s.media_url]))) continue;
    const { error } = await db.from("statuses").delete().eq("id", s.id);
    if (error) stats.errors.push("Status delete: " + error.message); else stats.statusesDeleted++;
  }

  return Response.json(stats, { headers: cors });
});
