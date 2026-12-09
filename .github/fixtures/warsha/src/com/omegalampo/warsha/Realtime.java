package com.omegalampo.warsha;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.InetSocketAddress;
import java.net.SocketTimeoutException;
import java.nio.charset.Charset;
import java.security.SecureRandom;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

import javax.net.ssl.SSLSocket;
import javax.net.ssl.SSLSocketFactory;

/**
 * Minimal Supabase Realtime client: a raw RFC 6455 websocket (no third-party jars) that
 * joins the Phoenix channel for one table and reports INSERTs. Plain Java, so the same
 * class runs in the app and in the JVM test harness.
 */
public class Realtime implements Runnable {

    private static final Charset UTF8 = Charset.forName("UTF-8");
    public static final String HOST = "fhtvvkfdbyezapimtfdk.supabase.co";
    private static final String PATH = "/realtime/v1/websocket?apikey=" + Api.ANON_KEY + "&vsn=1.0.0";

    /** Called from the reader thread. */
    public interface Listener {
        void onInsert(Map<String, Object> record);
        void onState(String state);
    }

    private final String accessToken;
    private final String table;
    private final Listener listener;

    private volatile boolean running = true;
    private SSLSocket sock;
    private InputStream in;
    private OutputStream out;
    private int ref = 1;

    public Realtime(String accessToken, String table, Listener listener) {
        this.accessToken = accessToken;
        this.table = table;
        this.listener = listener;
    }

    public void stop() {
        running = false;
        try { close(); } catch (Throwable ignored) { }
    }

    private void close() {
        try { if (sock != null) sock.close(); } catch (IOException ignored) { }
        sock = null;
    }

    /** Blocking: connect, join, read events, reconnect until stop(). Run it on its own thread. */
    public void run() {
        try {
            while (running) {
                try {
                    session();
                } catch (Throwable t) {
                    if (running) fire("error " + t.getClass().getSimpleName() + ": " + t.getMessage());
                }
                close();
                if (!running) break;
                fire("reconnecting");
                try { Thread.sleep(3000); } catch (InterruptedException e) { break; }
            }
        } catch (Throwable ignored) {
            // Nothing may escape this thread: on Android an uncaught background exception
            // kills the whole app, and a dropped socket is not worth a crash.
        }
        fire("stopped");
    }

    /** A listener that throws must not take the connection (or the app) down with it. */
    private void fire(String state) {
        try { listener.onState(state); } catch (Throwable ignored) { }
    }

    private void fireInsert(Map<String, Object> record) {
        try { listener.onInsert(record); } catch (Throwable ignored) { }
    }

    private void session() throws IOException {
        SSLSocket s = (SSLSocket) SSLSocketFactory.getDefault().createSocket();
        s.connect(new InetSocketAddress(HOST, 443), 15000);
        s.setSoTimeout(25000);
        sock = s;
        in = s.getInputStream();
        out = s.getOutputStream();

        String key = base64(randomBytes(16));
        String req = "GET " + PATH + "&access_token=" + accessToken + " HTTP/1.1\r\n"
                + "Host: " + HOST + "\r\n"
                + "Upgrade: websocket\r\n"
                + "Connection: Upgrade\r\n"
                + "Sec-WebSocket-Key: " + key + "\r\n"
                + "Sec-WebSocket-Version: 13\r\n"
                + "User-Agent: sanaye3\r\n\r\n";
        out.write(req.getBytes(UTF8));
        out.flush();

        String status = readLine(in);
        if (status == null || status.indexOf(" 101") < 0) {
            throw new IOException("handshake refused: " + status);
        }
        String line;
        while ((line = readLine(in)) != null && line.length() > 0) { /* skip headers */ }

        sendText(accessTokenMessage());
        sendText(joinMessage());
        fire("handshake ok, join sent");

        while (running) {
            int op;
            byte[] payload;
            try {
                op = in.read();
                if (op < 0) throw new IOException("socket closed");
                payload = readFrame(op);
            } catch (SocketTimeoutException timeout) {
                sendText(heartbeat());
                continue;
            }
            int code = op & 0x0F;
            if (code == 0x8) throw new IOException("server closed");
            if (code == 0x9) { writeFrame(0xA, payload); continue; }
            if (code != 0x1) continue;
            handle(new String(payload, UTF8));
        }
    }

    private String accessTokenMessage() {
        return "{\"topic\":\"realtime:public:" + table + "\",\"event\":\"access_token\","
                + "\"payload\":{\"access_token\":\"" + accessToken + "\"},\"ref\":null}";
    }

    private String joinMessage() {
        StringBuilder b = new StringBuilder();
        b.append("{\"topic\":\"realtime:public:").append(table).append("\",");
        b.append("\"event\":\"phx_join\",\"payload\":{\"config\":{\"postgres_changes\":[");
        b.append("{\"event\":\"INSERT\",\"schema\":\"public\",\"table\":\"").append(table).append("\"}]},");
        b.append("\"access_token\":\"").append(accessToken).append("\"},");
        b.append("\"ref\":\"").append(ref++).append("\"}");
        return b.toString();
    }

    private String heartbeat() {
        return "{\"topic\":\"phoenix\",\"event\":\"heartbeat\",\"payload\":{},\"ref\":\"" + (ref++) + "\"}";
    }

    private void handle(String text) {
        try {
            handle0(text);
        } catch (Throwable ignored) {
            // A frame we cannot parse is not a reason to die; the next frame may be fine.
        }
    }

    private void handle0(String text) {
        Object parsed = Api.Json.parse(text);
        if (!(parsed instanceof Map)) return;
        Map<String, Object> msg = Api.Json.asObject(parsed);
        String event = Api.Json.str(msg, "event");
        if ("phx_reply".equals(event)) {
            Object payload = msg.get("payload");
            String status = payload instanceof Map ? Api.Json.str(Api.Json.asObject(payload), "status") : "";
            fire("join reply: " + status);
            return;
        }
        if ("system".equals(event)) {
            fire("system: " + Api.Json.str(msg, "payload"));
            return;
        }
        if (!"postgres_changes".equals(event)) {
            fire("other event " + event + ": " + (text.length() > 160 ? text.substring(0, 160) : text));
            return;
        }
        Object payload = msg.get("payload");
        if (!(payload instanceof Map)) return;
        Object data = Api.Json.asObject(payload).get("data");
        if (!(data instanceof Map)) return;
        Map<String, Object> d = Api.Json.asObject(data);
        String type = Api.Json.str(d, "type");
        if (type != null && type.length() > 0 && !"INSERT".equals(type)) return;
        Object rec = d.get("record");
        if (rec instanceof Map) fireInsert(Api.Json.asObject(rec));
    }

    // ---------- RFC 6455 framing ----------

    private void sendText(String s) throws IOException {
        writeFrame(0x1, s.getBytes(UTF8));
    }

    private void writeFrame(int opcode, byte[] payload) throws IOException {
        ByteArrayOutputStream f = new ByteArrayOutputStream();
        f.write(0x80 | opcode);
        int len = payload.length;
        if (len < 126) {
            f.write(0x80 | len);
        } else if (len < 65536) {
            f.write(0x80 | 126);
            f.write((len >> 8) & 0xFF);
            f.write(len & 0xFF);
        } else {
            f.write(0x80 | 127);
            for (int i = 7; i >= 0; i--) f.write((int) ((((long) len) >> (8 * i)) & 0xFF));
        }
        byte[] mask = randomBytes(4);
        f.write(mask, 0, 4);
        for (int i = 0; i < len; i++) f.write(payload[i] ^ mask[i & 3]);
        out.write(f.toByteArray());
        out.flush();
    }

    private byte[] readFrame(int firstByte) throws IOException {
        int b1 = in.read();
        if (b1 < 0) throw new IOException("closed in frame header");
        int len = b1 & 0x7F;
        if (len == 126) {
            len = (in.read() << 8) | in.read();
        } else if (len == 127) {
            long l = 0;
            for (int i = 0; i < 8; i++) l = (l << 8) | in.read();
            len = (int) l;
        }
        byte[] mask = null;
        if ((b1 & 0x80) != 0) {
            mask = new byte[4];
            readFully(mask, 4);
        }
        byte[] payload = new byte[len];
        readFully(payload, len);
        if (mask != null) for (int i = 0; i < len; i++) payload[i] ^= mask[i & 3];
        return payload;
    }

    private void readFully(byte[] buf, int len) throws IOException {
        int got = 0;
        while (got < len) {
            int n = in.read(buf, got, len - got);
            if (n < 0) throw new IOException("eof");
            got += n;
        }
    }

    private static String readLine(InputStream in) throws IOException {
        ByteArrayOutputStream b = new ByteArrayOutputStream();
        int c;
        while ((c = in.read()) >= 0) {
            if (c == '\n') break;
            if (c != '\r') b.write(c);
        }
        if (c < 0 && b.size() == 0) return null;
        return new String(b.toByteArray(), UTF8);
    }

    private static byte[] randomBytes(int n) {
        byte[] b = new byte[n];
        new SecureRandom().nextBytes(b);
        return b;
    }

    private static String base64(byte[] raw) {
        String table = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
        StringBuilder out = new StringBuilder();
        for (int i = 0; i < raw.length; i += 3) {
            int b0 = raw[i] & 0xFF;
            int b1 = i + 1 < raw.length ? raw[i + 1] & 0xFF : 0;
            int b2 = i + 2 < raw.length ? raw[i + 2] & 0xFF : 0;
            out.append(table.charAt(b0 >> 2));
            out.append(table.charAt(((b0 & 3) << 4) | (b1 >> 4)));
            out.append(i + 1 < raw.length ? table.charAt(((b1 & 15) << 2) | (b2 >> 6)) : '=');
            out.append(i + 2 < raw.length ? table.charAt(b2 & 63) : '=');
        }
        return out.toString();
    }

    /** Convenience for tests and for the app: the record's trade/description/address as text. */
    public static String describe(Map<String, Object> row) {
        String trade = Api.Json.str(row, "subject");
        String desc = Api.Json.str(row, "details");
        String addr = Api.Json.str(row, "address");
        return (trade == null ? "" : trade) + " — " + (desc == null ? "" : desc)
                + (addr == null || addr.length() == 0 ? "" : " · " + addr);
    }

    @SuppressWarnings("unused")
    private static Map<String, Object> emptyRow() {
        return new HashMap<String, Object>();
    }

    @SuppressWarnings("unused")
    private static int size(List<?> l) {
        return l == null ? 0 : l.size();
    }
}
