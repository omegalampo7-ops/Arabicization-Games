package com.omegalampo.warsha;

import android.content.Context;
import android.content.SharedPreferences;

/**
 * Android adapter over Api: keeps the session in SharedPreferences and never throws,
 * so the screens can call it from a background thread and just read the status string.
 */
public class Backend {

    private static SharedPreferences prefs(Context c) {
        return c.getSharedPreferences("warsha", Context.MODE_PRIVATE);
    }

    public static Api.Session session(Context c) {
        SharedPreferences p = prefs(c);
        Api.Session s = new Api.Session();
        s.accessToken = p.getString("token", null);
        s.refreshToken = p.getString("refresh", null);
        s.userId = p.getString("uid", null);
        s.email = p.getString("email", null);
        s.expiresAt = p.getLong("expires_at", 0L);
        return s;
    }

    public static void saveSession(Context c, Api.Session s) {
        prefs(c).edit().putString("token", s.accessToken)
                .putString("refresh", s.refreshToken)
                .putString("uid", s.userId)
                .putLong("expires_at", s.expiresAt)
                .putString("email", s.email == null ? "" : s.email).apply();
    }

    /** The access token dies after an hour; trade the refresh token for a new one first. */
    public static Api.Session freshSession(Context c) {
        Api.Session s = session(c);
        if (s.refreshToken == null || !s.stale()) return s;
        return refreshNow(c, s);
    }

    /** One refresh at a time: Supabase rotates the refresh token, so two racing calls would log out. */
    private static synchronized Api.Session refreshNow(Context c, Api.Session old) {
        Api.Session cur = session(c);
        if (cur.accessToken != null && !cur.accessToken.equals(old.accessToken) && !cur.stale()) return cur;
        try {
            Api.Session n = Api.refresh(old.refreshToken);
            if (n.ok()) {
                saveSession(c, n);
                return n;
            }
        } catch (Exception ignored) { }
        return old;
    }

    private static String shortError(Exception e) {
        String m = e.getMessage();
        return "تعذّر الاتصال" + (m == null ? "" : " (" + m + ")");
    }

    private static String apiError(Api.Reply r) {
        String body = r.body == null ? "" : r.body;
        if (body.length() > 140) body = body.substring(0, 140);
        return "خطأ " + r.code + ": " + body;
    }

    /** Ask Supabase Auth to email a code. Returns "ok" or an Arabic error. */
    public static String sendCode(String email) {
        try {
            Api.Reply r = Api.sendCode(email);
            return r.ok() ? "ok" : apiError(r);
        } catch (Exception e) {
            return shortError(e);
        }
    }

    /** Verify the emailed code. On success the session is stored. Returns "ok" / "bad" / error. */
    public static String verify(Context c, String email, String code) {
        try {
            Api.Session s = Api.verifyCode(email, code);
            if (!s.ok()) return "bad";
            if (s.email == null) s.email = email;
            saveSession(c, s);
            prefs(c).edit().putString("email", email).apply();
            return "ok";
        } catch (Exception e) {
            return shortError(e);
        }
    }

    /** Email + password sign-in. Same session storage as the code path. */
    public static String passwordSignIn(Context c, String email, String password) {
        try {
            Api.Session s = Api.signInWithPassword(email, password);
            if (!s.ok()) return "البريد أو كلمة المرور غير صحيحة";
            if (s.email == null) s.email = email;
            saveSession(c, s);
            prefs(c).edit().putString("email", email).apply();
            return "ok";
        } catch (Exception e) {
            return shortError(e);
        }
    }

    public static String saveProfile(Context c, String role, String trade) {
        try {
            Api.Session s = freshSession(c);
            Api.Reply r = Api.saveProfile(s, role, trade);
            if (r.code == 401) r = Api.saveProfile(refreshNow(c, s), role, trade);
            return r.ok() ? "ok" : apiError(r);
        } catch (Exception e) {
            return shortError(e);
        }
    }

    public static String newRequest(Context c, String trade, String desc, String addr) {
        try {
            Api.Session s = freshSession(c);
            Api.Reply r = Api.createRequest(s, trade, desc, addr);
            if (r.code == 401) r = Api.createRequest(refreshNow(c, s), trade, desc, addr);
            return r.ok() ? "ok" : apiError(r);
        } catch (Exception e) {
            return shortError(e);
        }
    }

    /** Rows of {trade, description, address, created_at}. Empty on error; the error is in lastError. */
    public static String lastError = "";

    public static String[][] listRequests(Context c, String trade) {
        lastError = "";
        try {
            Api.Session s = freshSession(c);
            java.util.List<String[]> rows = Api.listRequests(s, trade);
            if (Api.lastListCode == 401) rows = Api.listRequests(refreshNow(c, s), trade);
            return rows.toArray(new String[0][]);
        } catch (Exception e) {
            lastError = shortError(e);
            return new String[0][];
        }
    }
}
