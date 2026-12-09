package com.omegalampo.warsha;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.Charset;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * Plain-Java client for the sanaye3 Supabase (shared with the teachers app: separate tables) project. No Android types, so it runs
 * on the JVM (tests) and inside the app. Auth (email code) is done by Supabase Auth,
 * not by us: we only send the address and verify the code it issues.
 */
public class Api {

    public static final String BASE = "https://fhtvvkfdbyezapimtfdk.supabase.co";
    public static final String ANON_KEY = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImZodHZ2a2ZkYnllemFwaW10ZmRrIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTY2OTczNzEsImV4cCI6MjExMjI3MzM3MX0.xuYlEyKz5Hd2O78MzLN2_p1qGXkn8_NZHjeMWnCrdCM";

    private static final Charset UTF8 = Charset.forName("UTF-8");

    public static class Reply {
        public final int code;
        public final String body;
        public Reply(int code, String body) { this.code = code; this.body = body; }
        public boolean ok() { return code >= 200 && code < 300; }
        public String toString() { return code + " " + body; }
    }

    public static class Session {
        public String accessToken;
        public String refreshToken;
        public String userId;
        public String email;
        public long expiresAt;   // epoch millis, 0 when unknown
        public boolean ok() { return accessToken != null && userId != null; }
        public boolean stale() { return expiresAt > 0 && System.currentTimeMillis() > expiresAt - 120000L; }
    }

    // ---------- transport ----------

    private static Reply send(String method, String path, String json, String bearer) throws IOException {
        return send(method, path, json, bearer, null);
    }

    private static Reply send(String method, String path, String json, String bearer, String prefer) throws IOException {
        HttpURLConnection c = (HttpURLConnection) new URL(BASE + path).openConnection();
        c.setRequestMethod(method);
        c.setConnectTimeout(15000);
        c.setReadTimeout(20000);
        c.setRequestProperty("apikey", ANON_KEY);
        c.setRequestProperty("Authorization", "Bearer " + (bearer == null ? ANON_KEY : bearer));
        c.setRequestProperty("Content-Type", "application/json; charset=utf-8");
        c.setRequestProperty("Accept", "application/json");
        if (prefer != null) c.setRequestProperty("Prefer", prefer);
        if (json != null) {
            c.setDoOutput(true);
            byte[] out = json.getBytes(UTF8);
            c.setFixedLengthStreamingMode(out.length);
            OutputStream os = c.getOutputStream();
            os.write(out);
            os.close();
        }
        int code = c.getResponseCode();
        InputStream in = code >= 400 ? c.getErrorStream() : c.getInputStream();
        String body = in == null ? "" : readAll(in);
        c.disconnect();
        return new Reply(code, body);
    }

    private static String readAll(InputStream in) throws IOException {
        ByteArrayOutputStream bos = new ByteArrayOutputStream();
        byte[] buf = new byte[4096];
        int n;
        while ((n = in.read(buf)) > 0) bos.write(buf, 0, n);
        in.close();
        return new String(bos.toByteArray(), UTF8);
    }

    // ---------- auth (Supabase Auth) ----------

    /** Ask Supabase to email a one-time code to this address. Creates the user if new. */
    public static Reply sendCode(String email) throws IOException {
        Map<String, Object> body = new HashMap<String, Object>();
        body.put("email", email);
        body.put("create_user", Boolean.TRUE);
        return send("POST", "/auth/v1/otp", Json.write(body), null);
    }

    /** Exchange the emailed code for a session (access token + user id). */
    public static Session verifyCode(String email, String code) throws IOException {
        Map<String, Object> body = new HashMap<String, Object>();
        body.put("email", email);
        body.put("token", code.trim());
        body.put("type", "email");
        Reply r = send("POST", "/auth/v1/verify", Json.write(body), null);
        Session s = new Session();
        s.email = email;
        if (!r.ok()) return s;
        Map<String, Object> m = Json.asObject(Json.parse(r.body));
        s.accessToken = Json.str(m, "access_token");
        s.refreshToken = Json.str(m, "refresh_token");
        s.expiresAt = expiryOf(m);
        Object user = m.get("user");
        if (user instanceof Map) {
            Map<String, Object> u = Json.asObject(user);
            s.userId = Json.str(u, "id");
            if (s.email == null) s.email = Json.str(u, "email");
        }
        return s;
    }

    /** Sign in with an email and a password, no email code involved. */
    public static Session signInWithPassword(String email, String password) throws IOException {
        Map<String, Object> body = new HashMap<String, Object>();
        body.put("email", email);
        body.put("password", password);
        Reply r = send("POST", "/auth/v1/token?grant_type=password", Json.write(body), null);
        Session s = new Session();
        s.email = email;
        if (!r.ok()) return s;
        Map<String, Object> m = Json.asObject(Json.parse(r.body));
        s.accessToken = Json.str(m, "access_token");
        s.refreshToken = Json.str(m, "refresh_token");
        s.expiresAt = expiryOf(m);
        Object user = m.get("user");
        if (user instanceof Map) s.userId = Json.str(Json.asObject(user), "id");
        return s;
    }

    /**
     * Trade a refresh token for a fresh session. The access token lasts one hour, so a client
     * that wants to stay connected has to call this instead of silently going quiet.
     */
    public static Session refresh(String refreshToken) throws IOException {
        Map<String, Object> body = new HashMap<String, Object>();
        body.put("refresh_token", refreshToken);
        Reply r = send("POST", "/auth/v1/token?grant_type=refresh_token", Json.write(body), null);
        Session s = new Session();
        if (!r.ok()) return s;
        Map<String, Object> m = Json.asObject(Json.parse(r.body));
        s.accessToken = Json.str(m, "access_token");
        s.refreshToken = Json.str(m, "refresh_token");
        s.expiresAt = expiryOf(m);
        Object user = m.get("user");
        if (user instanceof Map) {
            Map<String, Object> u = Json.asObject(user);
            s.userId = Json.str(u, "id");
            s.email = Json.str(u, "email");
        }
        return s;
    }

    private static long expiryOf(Map<String, Object> m) {
        Object v = m.get("expires_in");
        long secs = 0;
        if (v instanceof Number) secs = ((Number) v).longValue();
        else if (v instanceof String) {
            try { secs = Long.parseLong((String) v); } catch (NumberFormatException ignored) { }
        }
        return secs > 0 ? System.currentTimeMillis() + secs * 1000L : 0L;
    }

    // ---------- data (PostgREST) ----------

    /** Insert or update this user's profile row (role + trade for craftsmen). */
    public static Reply saveProfile(Session s, String role, String trade) throws IOException {
        // The app speaks customer/provider; the database speaks customer/craftsman.
        String dbRole = "provider".equals(role) ? "workshop" : "customer";
        Map<String, Object> row = new HashMap<String, Object>();
        row.put("id", s.userId);
        row.put("email", s.email);
        row.put("role", dbRole);
        if (trade != null && trade.length() > 0) row.put("subject", trade);
        List<Object> rows = new ArrayList<Object>();
        rows.add(row);
        return send("POST", "/rest/v1/workshop_profiles?on_conflict=id", Json.write(rows), s.accessToken,
                "resolution=merge-duplicates,return=minimal");
    }

    /** Create a customer request. Returns the new row id as text, or null on failure. */
    public static Reply createRequest(Session s, String trade, String description, String address) throws IOException {
        Map<String, Object> row = new HashMap<String, Object>();
        row.put("customer_id", s.userId);
        row.put("subject", trade);
        row.put("details", description);
        row.put("address", address);
        List<Object> rows = new ArrayList<Object>();
        rows.add(row);
        return send("POST", "/rest/v1/repair_requests?select=id,created_at", Json.write(rows), s.accessToken);
    }

    /** HTTP status of the last listRequests call, so callers can react to a 401. */
    public static int lastListCode = 0;

    /** Requests visible to this user (RLS decides: own rows, or a craftsman's trade). */
    public static List<String[]> listRequests(Session s, String trade) throws IOException {
        String path = "/rest/v1/repair_requests?select=subject,details,address,created_at&order=created_at.desc&limit=20";
        if (trade != null && trade.length() > 0) path = path + "&subject=eq." + enc(trade);
        Reply r = send("GET", path, null, s.accessToken);
        lastListCode = r.code;
        List<String[]> out = new ArrayList<String[]>();
        if (!r.ok()) return out;
        Object parsed = Json.parse(r.body);
        if (!(parsed instanceof List)) return out;
        List<?> rows = (List<?>) parsed;
        for (int i = 0; i < rows.size(); i++) {
            Map<String, Object> row = Json.asObject(rows.get(i));
            out.add(new String[] {
                    Json.str(row, "subject"),
                    Json.str(row, "details"),
                    Json.str(row, "address"),
                    Json.str(row, "created_at")
            });
        }
        return out;
    }

    private static String enc(String v) {
        StringBuilder b = new StringBuilder();
        byte[] bytes = v.getBytes(UTF8);
        for (int i = 0; i < bytes.length; i++) {
            int c = bytes[i] & 0xFF;
            boolean plain = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')
                    || c == '-' || c == '_' || c == '.' || c == '~';
            if (plain) b.append((char) c);
            else b.append('%').append(String.format("%02X", c));
        }
        return b.toString();
    }

    // ---------- tiny JSON reader/writer (no dependencies) ----------

    static class Json {
        private final String s;
        private int i;

        private Json(String s) { this.s = s; }

        static Object parse(String text) {
            Json j = new Json(text);
            j.ws();
            Object v = j.value();
            return v;
        }

        private void ws() {
            while (i < s.length() && Character.isWhitespace(s.charAt(i))) i++;
        }

        private Object value() {
            if (i >= s.length()) return null;
            char c = s.charAt(i);
            if (c == '{') return object();
            if (c == '[') return array();
            if (c == '"') return string();
            if (s.startsWith("true", i)) { i += 4; return Boolean.TRUE; }
            if (s.startsWith("false", i)) { i += 5; return Boolean.FALSE; }
            if (s.startsWith("null", i)) { i += 4; return null; }
            return number();
        }

        private Map<String, Object> object() {
            Map<String, Object> m = new HashMap<String, Object>();
            i++; // {
            ws();
            if (i < s.length() && s.charAt(i) == '}') { i++; return m; }
            while (i < s.length()) {
                ws();
                String k = string();
                ws();
                if (i < s.length() && s.charAt(i) == ':') i++;
                ws();
                m.put(k, value());
                ws();
                if (i < s.length() && s.charAt(i) == ',') { i++; continue; }
                if (i < s.length() && s.charAt(i) == '}') { i++; break; }
                break;
            }
            return m;
        }

        private List<Object> array() {
            List<Object> list = new ArrayList<Object>();
            i++; // [
            ws();
            if (i < s.length() && s.charAt(i) == ']') { i++; return list; }
            while (i < s.length()) {
                ws();
                list.add(value());
                ws();
                if (i < s.length() && s.charAt(i) == ',') { i++; continue; }
                if (i < s.length() && s.charAt(i) == ']') { i++; break; }
                break;
            }
            return list;
        }

        private String string() {
            if (i >= s.length() || s.charAt(i) != '"') return null;
            i++;
            StringBuilder b = new StringBuilder();
            while (i < s.length()) {
                char c = s.charAt(i++);
                if (c == '"') break;
                if (c != '\\') { b.append(c); continue; }
                if (i >= s.length()) break;
                char e = s.charAt(i++);
                switch (e) {
                    case 'n': b.append('\n'); break;
                    case 't': b.append('\t'); break;
                    case 'r': b.append('\r'); break;
                    case 'b': b.append('\b'); break;
                    case 'f': b.append('\f'); break;
                    case 'u':
                        if (i + 4 <= s.length()) {
                            b.append((char) Integer.parseInt(s.substring(i, i + 4), 16));
                            i += 4;
                        }
                        break;
                    default: b.append(e);
                }
            }
            return b.toString();
        }

        private Object number() {
            int start = i;
            while (i < s.length() && "-+.eE0123456789".indexOf(s.charAt(i)) >= 0) i++;
            try { return Double.valueOf(s.substring(start, i)); } catch (NumberFormatException ex) { return null; }
        }

        @SuppressWarnings("unchecked")
        static Map<String, Object> asObject(Object o) {
            return o instanceof Map ? (Map<String, Object>) o : new HashMap<String, Object>();
        }

        static String str(Map<String, Object> m, String key) {
            Object v = m.get(key);
            if (v == null) return "";
            if (v instanceof String) return (String) v;
            if (v instanceof Double) {
                double d = (Double) v;
                if (d == Math.rint(d)) return String.valueOf((long) d);
                return String.valueOf(d);
            }
            return String.valueOf(v);
        }

        static String write(Object o) {
            StringBuilder b = new StringBuilder();
            write(o, b);
            return b.toString();
        }

        private static void write(Object o, StringBuilder b) {
            if (o == null) { b.append("null"); return; }
            if (o instanceof String) { quote((String) o, b); return; }
            if (o instanceof Boolean || o instanceof Number) { b.append(o.toString()); return; }
            if (o instanceof Map) {
                b.append('{');
                boolean first = true;
                Map<?, ?> m = (Map<?, ?>) o;
                for (Map.Entry<?, ?> e : m.entrySet()) {
                    if (!first) b.append(',');
                    first = false;
                    quote(String.valueOf(e.getKey()), b);
                    b.append(':');
                    write(e.getValue(), b);
                }
                b.append('}');
                return;
            }
            if (o instanceof List) {
                b.append('[');
                List<?> l = (List<?>) o;
                for (int k = 0; k < l.size(); k++) {
                    if (k > 0) b.append(',');
                    write(l.get(k), b);
                }
                b.append(']');
                return;
            }
            quote(String.valueOf(o), b);
        }

        private static void quote(String v, StringBuilder b) {
            b.append('"');
            for (int k = 0; k < v.length(); k++) {
                char c = v.charAt(k);
                switch (c) {
                    case '"': b.append("\\\""); break;
                    case '\\': b.append("\\\\"); break;
                    case '\n': b.append("\\n"); break;
                    case '\r': b.append("\\r"); break;
                    case '\t': b.append("\\t"); break;
                    default:
                        if (c < 0x20) b.append(String.format("\\u%04x", (int) c));
                        else b.append(c);
                }
            }
            b.append('"');
        }
    }
}
