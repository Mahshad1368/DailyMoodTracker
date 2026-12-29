const APP_KEY = "mf_prod_2026_v2";

function json(data, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      "Content-Type": "application/json",
      "Access-Control-Allow-Origin": "*",
      "Access-Control-Allow-Headers": "Content-Type, X-User-ID, X-App-Key",
      "Access-Control-Allow-Methods": "GET, POST, PUT, DELETE, OPTIONS"
    }
  });
}

export default {
  async fetch(request, env) {
    if (request.method === "OPTIONS") return json({ ok: true });

    const url = new URL(request.url);
    if (url.pathname === "/health") {
      return json({ ok: true, service: "moodflex-api", version: "2.3" });
    }

    const appKey = request.headers.get("X-App-Key");
    const userId = request.headers.get("X-User-ID");
    if (appKey !== APP_KEY) return json({ error: "Unauthorized" }, 401);
    if (!userId || userId.length < 8) return json({ error: "Missing X-User-ID" }, 400);

    try {
      // Profile endpoints
      if (url.pathname === "/api/profile") {
        if (request.method === "GET") {
          const row = await env.DB.prepare("SELECT id, name, saved_custom_emojis, updated_at FROM users WHERE id = ?")
            .bind(userId).first();
          if (!row) return json({ exists: false });
          return json({
            exists: true,
            name: row.name,
            savedCustomEmojis: JSON.parse(row.saved_custom_emojis || "[]"),
            updatedAt: row.updated_at
          });
        }
        if (request.method === "PUT") {
          const body = await request.json();
          const now = new Date().toISOString();
          const name = typeof body.name === "string" ? body.name : "User";
          const emojis = JSON.stringify(Array.isArray(body.savedCustomEmojis) ? body.savedCustomEmojis : []);
          await env.DB.prepare(
            "INSERT INTO users (id, name, saved_custom_emojis, updated_at) VALUES (?, ?, ?, ?) ON CONFLICT(id) DO UPDATE SET name = excluded.name, saved_custom_emojis = excluded.saved_custom_emojis, updated_at = excluded.updated_at"
          ).bind(userId, name, emojis, now).run();
          return json({ ok: true, updatedAt: now });
        }
      }

      // AI Weekly Wrapped Story
      if (url.pathname === "/api/insights/weekly-story" && request.method === "GET") {
        const sevenDaysAgo = new Date(Date.now() - 7 * 24 * 60 * 60 * 1000).toISOString();
        const { results } = await env.DB.prepare(
          "SELECT date, mood, note, tags FROM entries WHERE user_id = ? AND deleted_at IS NULL AND date >= ? ORDER BY date DESC LIMIT 40"
        ).bind(userId, sevenDaysAgo).all();

        const rows = results || [];
        if (rows.length === 0) {
          return json({
            headline: "Start Your Week",
            summary: "Log a few moods this week to unlock your personalized AI Weekly Reflection.",
            topMood: "neutral",
            entryCount: 0
          });
        }

        const counts = {};
        for (const r of rows) {
          counts[r.mood] = (counts[r.mood] || 0) + 1;
        }
        const topMood = Object.entries(counts).sort((a, b) => b[1] - a[1])[0][0];

        let aiSummary = `You logged ${rows.length} mood check-ins this week, with ${topMood} showing up most often.`;
        let headline = "Your Weekly Reflection";

        if (env.AI) {
          try {
            const compactLogs = rows.slice(0, 15).map(r => `- ${r.mood} (tags: ${r.tags}): ${(r.note || "").slice(0, 80)}`).join("\n");
            const aiResp = await env.AI.run("@cf/meta/llama-3.1-8b-instruct", {
              messages: [
                {
                  role: "system",
                  content: "You are a warm, concise emotional wellness coach. Respond with strictly valid JSON: {\"headline\": \"3-5 words\", \"summary\": \"2 short warm sentences summarizing patterns and 1 gentle encouragement\"}."
                },
                {
                  role: "user",
                  content: `Here are the user's mood check-ins from the past 7 days (total ${rows.length}):\n${compactLogs}`
                }
              ],
              max_tokens: 140
            });
            const raw = aiResp?.response || "";
            const match = raw.match(/\{[\s\S]*\}/);
            if (match) {
              const parsed = JSON.parse(match[0]);
              if (parsed.headline) headline = parsed.headline;
              if (parsed.summary) aiSummary = parsed.summary;
            }
          } catch (aiErr) {
            // Fall back gracefully to deterministic summary
          }
        }

        return json({
          headline,
          summary: aiSummary,
          topMood,
          entryCount: rows.length
        });
      }

      // Entries batch upsert (V1 & V2 compatible)
      if (url.pathname === "/api/entries/batch" && request.method === "POST") {
        const body = await request.json();
        const items = Array.isArray(body.entries) ? body.entries : [];
        const now = new Date().toISOString();

        await env.DB.prepare(
          "INSERT OR IGNORE INTO users (id, name, saved_custom_emojis, updated_at) VALUES (?, 'User', '[]', ?)"
        ).bind(userId, now).run();

        const stmt = env.DB.prepare(
          `INSERT INTO entries (
             id, user_id, date, mood, custom_emoji, spectrum_mood, custom_mood_name,
             custom_color_hex, custom_shape, note, tags, photo_file_name,
             audio_file_name, audio_duration, updated_at, deleted_at
           )
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NULL)
           ON CONFLICT(id) DO UPDATE SET
             date = excluded.date,
             mood = excluded.mood,
             custom_emoji = excluded.custom_emoji,
             spectrum_mood = CASE WHEN ? = 1 THEN excluded.spectrum_mood ELSE entries.spectrum_mood END,
             custom_mood_name = CASE WHEN ? = 1 THEN excluded.custom_mood_name ELSE entries.custom_mood_name END,
             custom_color_hex = CASE WHEN ? = 1 THEN excluded.custom_color_hex ELSE entries.custom_color_hex END,
             custom_shape = CASE WHEN ? = 1 THEN excluded.custom_shape ELSE entries.custom_shape END,
             note = excluded.note,
             tags = excluded.tags,
             photo_file_name = COALESCE(excluded.photo_file_name, entries.photo_file_name),
             audio_file_name = COALESCE(excluded.audio_file_name, entries.audio_file_name),
             audio_duration = COALESCE(excluded.audio_duration, entries.audio_duration),
             updated_at = excluded.updated_at
           WHERE entries.deleted_at IS NULL AND entries.user_id = excluded.user_id`
        );

        const batch = items.map(e => {
          const isV2 = Object.prototype.hasOwnProperty.call(e, "spectrumMood") ? 1 : 0;
          return stmt.bind(
            e.id,
            userId,
            e.date,
            e.mood,
            e.customEmoji ?? null,
            e.spectrumMood ?? null,
            e.customMoodName ?? null,
            e.customColorHex ?? null,
            e.customShape ?? null,
            e.note ?? "",
            JSON.stringify(Array.isArray(e.tags) ? e.tags : []),
            e.photoFileName ?? null,
            e.audioFileName ?? null,
            e.audioDuration ?? null,
            now,
            isV2,
            isV2,
            isV2,
            isV2
          );
        });

        if (batch.length > 0) {
          await env.DB.batch(batch);
        }
        return json({ ok: true, syncedCount: batch.length });
      }

      // List entries
      if (url.pathname === "/api/entries" && request.method === "GET") {
        const { results } = await env.DB.prepare(
          `SELECT id, date, mood, custom_emoji, spectrum_mood, custom_mood_name,
                  custom_color_hex, custom_shape, note, tags, photo_file_name,
                  audio_file_name, audio_duration
           FROM entries
           WHERE user_id = ? AND deleted_at IS NULL
           ORDER BY date DESC`
        ).bind(userId).all();

        const entries = (results || []).map(r => ({
          id: r.id,
          date: r.date,
          mood: r.mood,
          customEmoji: r.custom_emoji,
          spectrumMood: r.spectrum_mood ?? null,
          customMoodName: r.custom_mood_name ?? null,
          customColorHex: r.custom_color_hex ?? null,
          customShape: r.custom_shape ?? null,
          note: r.note,
          tags: JSON.parse(r.tags || "[]"),
          photoFileName: r.photo_file_name,
          audioFileName: r.audio_file_name,
          audioDuration: r.audio_duration
        }));
        return json({ entries });
      }

      // Delete entry
      if (url.pathname.startsWith("/api/entries/") && request.method === "DELETE") {
        const entryId = url.pathname.replace("/api/entries/", "");
        const existing = await env.DB.prepare(
          "SELECT photo_file_name, audio_file_name FROM entries WHERE id = ? AND user_id = ?"
        ).bind(entryId, userId).first();

        if (existing) {
          if (existing.photo_file_name) await env.MEDIA.delete(`${userId}/${existing.photo_file_name}`);
          if (existing.audio_file_name) await env.MEDIA.delete(`${userId}/${existing.audio_file_name}`);
          const now = new Date().toISOString();
          await env.DB.prepare(
            `UPDATE entries
             SET mood = 'neutral',
                 custom_emoji = NULL,
                 spectrum_mood = NULL,
                 custom_mood_name = NULL,
                 custom_color_hex = NULL,
                 custom_shape = NULL,
                 note = '',
                 tags = '[]',
                 photo_file_name = NULL,
                 audio_file_name = NULL,
                 audio_duration = NULL,
                 deleted_at = ?,
                 updated_at = ?
             WHERE id = ? AND user_id = ?`
          ).bind(now, now, entryId, userId).run();
        }
        return json({ ok: true });
      }

      // Media upload/download in R2
      if (url.pathname.startsWith("/api/media/")) {
        const fileName = decodeURIComponent(url.pathname.replace("/api/media/", ""));
        if (!fileName || fileName.includes("..")) return json({ error: "Invalid file name" }, 400);
        const key = `${userId}/${fileName}`;

        if (request.method === "PUT") {
          const contentType = request.headers.get("Content-Type") || "application/octet-stream";
          await env.MEDIA.put(key, request.body, { httpMetadata: { contentType } });
          return json({ ok: true, key });
        }

        if (request.method === "GET") {
          const obj = await env.MEDIA.get(key);
          if (!obj) return json({ error: "Not found" }, 404);
          return new Response(obj.body, {
            headers: {
              "Content-Type": obj.httpMetadata?.contentType || "application/octet-stream",
              "Cache-Control": "private, max-age=31536000"
            }
          });
        }
      }

      return json({ error: "Not found" }, 404);
    } catch (err) {
      return json({ error: err.message || "Internal error" }, 500);
    }
  }
};
