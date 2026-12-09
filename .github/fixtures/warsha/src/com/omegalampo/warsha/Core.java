package com.omegalampo.warsha;

import java.util.ArrayList;
import java.util.List;
import java.util.Random;

/** Plain-Java flow logic: signup code, request creation, provider inbox. No Android types. */
public class Core {

    public interface Store {
        String get(String key);
        void put(String key, String value);
    }

    public static String newCode() {
        return String.format("%06d", new Random().nextInt(1000000));
    }

    public static String sendCode(Store s, String email) {
        if (email == null || email.indexOf('@') < 1) return null;
        String code = newCode();
        s.put("code_" + email, code);
        return code;
    }

    public static boolean verify(Store s, String email, String typed) {
        String saved = s.get("code_" + email);
        return saved != null && typed != null && saved.equals(typed.trim());
    }

    public static String newRequest(Store s, String trade, String desc, String addr, String email, long id) {
        if (trade == null || trade.length() == 0) return null;
        if (desc == null || desc.trim().length() < 3) return null;
        String row = trade + "|" + desc.trim() + "|" + addr + " · " + email + " · #" + id;
        String all = s.get("requests");
        s.put("requests", row + "\n" + (all == null ? "" : all));
        return String.valueOf(id);
    }

    public static String[] listRequests(Store s) {
        String all = s.get("requests");
        List<String> out = new ArrayList<String>();
        if (all != null) {
            for (String line : all.split("\n")) if (line.trim().length() > 0) out.add(line);
        }
        return out.toArray(new String[0]);
    }
}
