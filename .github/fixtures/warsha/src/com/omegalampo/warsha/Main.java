package com.omegalampo.warsha;

import android.app.Activity;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.content.SharedPreferences;
import android.graphics.Color;
import android.graphics.Typeface;
import android.os.Build;
import android.os.Bundle;
import android.text.InputType;
import android.view.Gravity;
import android.view.View;
import android.widget.Button;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

public class Main extends Activity {
    private static final int BG = 0xFF0F1317, CARD = 0xFF1A2027, ACCENT = 0xFFE8C35A,
            TEXT = 0xFFF2F4F6, DIM = 0xFF98A2AE, WARN = 0xFFE8795A;
    private static final String[] TRADES = {"صيانة دورية", "كهرباء سيارات", "سمكرة ودهان", "تكييف سيارات", "فرامل وعفشة", "بطارية وإطارات"};

    private SharedPreferences prefs;
    private LinearLayout root;
    private String role = "";      // customer | provider
    private String email = "";
    private String trade = "";
    private boolean verified = false;
    private String status = "";
    private boolean statusBad = false;
    private String[][] rows;       // provider inbox cache
    private boolean fetching = false;
    private Realtime rt;
    private boolean rtStarting = false;
    private boolean gone = false;   // activity destroyed: drop late UI work instead of throwing
    private long rtRetryAt = 0;
    private String rtState = "";   // connecting | live | down

    /** A unit of work that talks to the network; runs off the UI thread. */
    private interface Job { String run(); }

    @Override public void onCreate(Bundle b) {
        super.onCreate(b);
        prefs = getSharedPreferences("warsha", MODE_PRIVATE);
        role = prefs.getString("role", "");
        email = prefs.getString("email", "");
        trade = prefs.getString("subject", "");
        verified = prefs.getString("token", null) != null;
        createChannel();
        if (Build.VERSION.SDK_INT >= 33) {
            requestPermissions(new String[]{"android.permission.POST_NOTIFICATIONS"}, 1);
        }
        show();
    }

    // ---------- ui helpers ----------
    private void show() {
        if (gone) return;
        root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setBackgroundColor(BG);
        root.setLayoutDirection(View.LAYOUT_DIRECTION_RTL);
        root.setPadding(dp(20), dp(28), dp(20), dp(20));
        ScrollView sc = new ScrollView(this);
        sc.setBackgroundColor(BG);
        sc.addView(root);
        setContentView(sc);

        // No in-screen app title: the top bar already says "صنايع", and it was printed twice on every screen.
        if (role.length() == 0) screenRole();
        else if (!verified) screenVerify();
        else if (role.equals("customer")) screenCustomer();
        else screenProvider();

        if (status.length() > 0) {
            TextView s = new TextView(this);
            s.setText(status); s.setTextColor(statusBad ? WARN : ACCENT); s.setTextSize(14);
            s.setPadding(0, dp(10), 0, 0);
            root.addView(s, lp(6, 6));
        }
    }

    private void setStatus(String s, boolean bad) { status = s; statusBad = bad; }

    private void run(final Job job) {
        status = "جارٍ التنفيذ..."; statusBad = false;
        show();
        new Thread(new Runnable() {
            public void run() {
                final String result = job.run();
                runOnUiThread(new Runnable() {
                    public void run() {
                        handle(result);
                        show();
                    }
                });
            }
        }).start();
    }

    /** Screens override what a finished job means for them. */
    private void handle(String result) {
        if ("ok".equals(result)) { setStatus("تم", false); }
        else if ("bad".equals(result)) { setStatus("الرمز غير صحيح", true); }
        else setStatus(result, true);
    }

    private int dp(int v) { return (int) (v * getResources().getDisplayMetrics().density); }

    private static final String[] AR_MONTHS = {"يناير", "فبراير", "مارس", "أبريل", "مايو", "يونيو",
        "يوليو", "أغسطس", "سبتمبر", "أكتوبر", "نوفمبر", "ديسمبر"};

    /** 2026-12-08 -> "8 ديسمبر 2026". The ISO date is read as 8 December by one person and 12 August by the next. */
    static String dateAr(String iso) {
        if (iso == null || iso.length() < 10) return "";
        try {
            int y = Integer.parseInt(iso.substring(0, 4));
            int m = Integer.parseInt(iso.substring(5, 7));
            int d = Integer.parseInt(iso.substring(8, 10));
            if (m < 1 || m > 12) return iso.substring(0, 10);
            return d + " " + AR_MONTHS[m - 1] + " " + y;
        } catch (Exception e) {
            return iso.substring(0, 10);
        }
    }

    private TextView title(String t) {
        TextView v = new TextView(this);
        v.setText(t); v.setTextColor(ACCENT); v.setTextSize(26); v.setTypeface(Typeface.DEFAULT_BOLD);
        v.setGravity(Gravity.CENTER);
        root.addView(v, lp(0, 12));
        return v;
    }

    private TextView label(String t) {
        TextView v = new TextView(this);
        v.setText(t); v.setTextColor(DIM); v.setTextSize(14);
        root.addView(v, lp(10, 4));
        return v;
    }

    private LinearLayout.LayoutParams lp(int top, int bottom) {
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        p.topMargin = dp(top); p.bottomMargin = dp(bottom);
        return p;
    }

    private EditText field(String hint, int type) {
        EditText e = new EditText(this);
        e.setHint(hint); e.setTextColor(TEXT); e.setHintTextColor(DIM);
        e.setTextSize(17); e.setInputType(type);
        e.setBackgroundColor(CARD); e.setPadding(dp(12), dp(10), dp(12), dp(10));
        root.addView(e, lp(6, 6));
        return e;
    }

    private Button button(String t, View.OnClickListener l) {
        Button b = new Button(this);
        b.setText(t); b.setAllCaps(false); b.setTextSize(17);
        b.setOnClickListener(l);
        root.addView(b, lp(10, 4));
        return b;
    }

    private void note(String t) {
        TextView v = new TextView(this);
        v.setText(t); v.setTextColor(DIM); v.setTextSize(13);
        v.setPadding(0, dp(6), 0, dp(6));
        root.addView(v, lp(4, 4));
    }

    private void card(String head, String body) {
        LinearLayout c = new LinearLayout(this);
        c.setOrientation(LinearLayout.VERTICAL);
        c.setBackgroundColor(CARD);
        c.setPadding(dp(14), dp(12), dp(14), dp(12));
        TextView h = new TextView(this); h.setText(head); h.setTextColor(ACCENT); h.setTextSize(17);
        TextView t = new TextView(this); t.setText(body); t.setTextColor(TEXT); t.setTextSize(15);
        c.addView(h); c.addView(t);
        root.addView(c, lp(8, 8));
    }

    private void tradeRow(final boolean saveOnPick) {
        LinearLayout row = null;
        for (int i = 0; i < TRADES.length; i++) {
            if (i % 3 == 0) {
                row = new LinearLayout(this);
                row.setOrientation(LinearLayout.HORIZONTAL);
                root.addView(row, lp(4, 6));
            }
            final String t = TRADES[i];
            Button b = new Button(this);
            b.setText(t); b.setAllCaps(false);
            LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f);
            p.setMarginEnd(dp(6));
            row.addView(b, p);
            b.setOnClickListener(new View.OnClickListener() {
                public void onClick(View v) {
                    trade = t;
                    prefs.edit().putString("trade", trade).apply();
                    if (saveOnPick) {
                        run(new Job() { public String run() { return Backend.saveProfile(Main.this, role, trade); } });
                    } else {
                        show();
                    }
                }
            });
        }
    }

    // ---------- screens ----------
    private void screenRole() {
        note("اختر نوع حسابك");
        button("أنا صاحب سيارة — أبحث عن ورشة", new View.OnClickListener() {
            public void onClick(View v) {
                role = "customer"; prefs.edit().putString("role", role).apply(); status = ""; show();
            }
        });
        button("أنا ورشة — أريد طلبات الصيانة", new View.OnClickListener() {
            public void onClick(View v) {
                role = "provider"; prefs.edit().putString("role", role).apply(); status = ""; show();
            }
        });
    }

    private void screenVerify() {
        note("سجّل ببريدك الإلكتروني وسيصلك رمز تحقق.");
        final EditText mail = field("البريد الإلكتروني", InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS);
        if (email.length() > 0) mail.setText(email);
        final EditText code = field("رمز التحقق (6 أرقام)", InputType.TYPE_CLASS_NUMBER);

        button("إرسال الرمز", new View.OnClickListener() {
            public void onClick(View v) {
                email = mail.getText().toString().trim();
                if (email.length() < 5 || email.indexOf('@') < 1) { setStatus("اكتب بريدًا إلكترونيًا صحيحًا", true); show(); return; }
                prefs.edit().putString("email", email).apply();
                run(new Job() { public String run() { return Backend.sendCode(email); } });
            }
        });
        final EditText pass = field("كلمة المرور (إن كان لديك حساب بها)", InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_PASSWORD);
        button("الدخول بكلمة المرور", new View.OnClickListener() {
            public void onClick(View v) {
                email = mail.getText().toString().trim();
                final String pw = pass.getText().toString();
                if (email.length() < 5 || email.indexOf('@') < 1 || pw.length() < 6) {
                    setStatus("اكتب البريد وكلمة المرور", true); show(); return;
                }
                run(new Job() {
                    public String run() {
                        String r = Backend.passwordSignIn(Main.this, email, pw);
                        if ("ok".equals(r)) {
                            verified = true;
                            Backend.saveProfile(Main.this, role, trade);
                        }
                        return r;
                    }
                });
            }
        });
        button("تأكيد الرمز", new View.OnClickListener() {
            public void onClick(View v) {
                final String typed = code.getText().toString().trim();
                if (typed.length() < 4) { setStatus("اكتب الرمز الذي وصلك", true); show(); return; }
                run(new Job() {
                    public String run() {
                        String r = Backend.verify(Main.this, email, typed);
                        if ("ok".equals(r)) {
                            verified = true;
                            Backend.saveProfile(Main.this, role, trade);
                        }
                        return r;
                    }
                });
            }
        });
    }

    private void screenCustomer() {
        note("اطلب ورشة في دقيقة");
        label("نوع الخدمة");
        tradeRow(false);
        note("الخدمة المختارة: " + (trade.length() == 0 ? "لم تُختر بعد" : trade));

        final EditText desc = field("نوع السيارة والعطل (مثال: كيا سيراتو 2016، صوت في الفرامل)", InputType.TYPE_CLASS_TEXT);
        final EditText addr = field("المحافظة أو المنطقة", InputType.TYPE_CLASS_TEXT);

        button("إرسال الطلب", new View.OnClickListener() {
            public void onClick(View v) {
                final String d = desc.getText().toString().trim();
                final String a = addr.getText().toString().trim();
                if (trade.length() == 0) { setStatus("اختر نوع الخدمة أولًا", true); show(); return; }
                if (d.length() < 3) { setStatus("اكتب نوع السيارة والعطل", true); show(); return; }
                if (a.length() < 2) { setStatus("اكتب المحافظة أو المنطقة", true); show(); return; }
                run(new Job() { public String run() { return Backend.newRequest(Main.this, trade, d, a); } });
            }
        });
        button("تسجيل الخروج", new View.OnClickListener() {
            public void onClick(View v) { logout(); }
        });
    }

    private void screenProvider() {
        note("طلبات الصيانة الجديدة");
        if (trade.length() == 0) {
            label("اختر تخصص ورشتك لترى طلباته");
            tradeRow(true);
        } else {
            note("تخصصك: " + trade);
            note("يصلك الطلب فورًا والتطبيق مفتوح. إن أغلقته فستجده عند فتحه.");
        }

        if (trade.length() > 0) {
            if (rows == null && !fetching) {
                fetching = true;
                new Thread(new Runnable() {
                    public void run() {
                        final String[][] got = Backend.listRequests(Main.this, trade);
                        final String err = Backend.lastError;
                        runOnUiThread(new Runnable() {
                            public void run() {
                                fetching = false;
                                rows = got;
                                if (err != null && err.length() > 0) {
                                    setStatus(err, true);
                                } else {
                                    int seen = prefs.getInt("seen_" + trade, -1);
                                    if (seen >= 0 && got.length > seen) {
                                        setStatus("لديك " + (got.length - seen) + " طلب جديد", false);
                                    }
                                    prefs.edit().putInt("seen_" + trade, got.length).apply();
                                }
                                show();
                            }
                        });
                    }
                }).start();
                note("جارٍ تحميل الطلبات...");
            } else if (rows != null) {
                if (rows.length == 0) {
                    card("لا توجد طلبات بعد", "عندما يرسل صاحب سيارة طلبًا في " + trade + " سيظهر هنا.");
                } else {
                    for (int i = 0; i < rows.length; i++) {
                        String[] r = rows[i];
                        String when = r.length > 3 ? dateAr(r[3]) : "";
                        card(r.length > 1 ? r[0] + " — " + r[1] : "", (r.length > 2 ? r[2] : "") + (when.length() > 0 ? "  ·  " + when : ""));
                    }
                }
            }
        }

        button("تحديث", new View.OnClickListener() {
            public void onClick(View v) { rows = null; status = ""; show(); }
        });
        if (trade.length() > 0) {
            String live = "live".equals(rtState) ? "متصل — بانتظار الطلبات"
                    : "down".equals(rtState) ? "غير متصل — اضغط تحديث"
                    : "جارٍ الاتصال...";
            label(live);
            startRealtime();
        }
        button("تسجيل الخروج", new View.OnClickListener() {
            public void onClick(View v) { logout(); }
        });
    }

    /**
     * Supabase Realtime while the provider screen is open: the websocket pushes an INSERT
     * the moment a customer posts, so no timer is involved. Nothing runs once the app closes.
     */
    private void startRealtime() {
        if (rtStarting || rt != null || !verified || trade.length() == 0) return;
        rtStarting = true;
        final String wanted = trade;
        new Thread(new Runnable() {
            public void run() {
                try {
                    openSocket(wanted);
                } catch (Throwable t) {
                    rtStarting = false;
                    rtState = "down";
                    runOnUiThread(new Runnable() { public void run() { show(); } });
                }
            }
        }).start();
    }

    private void openSocket(String wanted) {
        {
            {
                // The access token lasts an hour; refresh it before we open the socket.
                Api.Session session = Backend.freshSession(Main.this);
                rtStarting = false;
                if (session.accessToken == null) {
                    rtState = "down";
                    runOnUiThread(new Runnable() { public void run() { show(); } });
                    return;
                }
                Realtime r = new Realtime(session.accessToken, "repair_requests", listener(wanted));
                rt = r;
                Thread t = new Thread(r);
                t.setDaemon(true);
                t.start();
            }
        }
    }

    private Realtime.Listener listener(final String wanted) {
        return new Realtime.Listener() {
            public void onInsert(java.util.Map<String, Object> record) {
                String got = Api.Json.str(record, "subject");
                if (got != null && got.length() > 0 && !got.equals(wanted)) return;
                final String line = Realtime.describe(record);
                runOnUiThread(new Runnable() {
                    public void run() {
                        if (gone) return;
                        rows = null;
                        setStatus("وصل طلب جديد", false);
                        show();
                        notifyNew(line);
                    }
                });
            }

            public void onState(String state) {
                String next;
                boolean subscribed = state.indexOf("Subscribed") >= 0 || state.startsWith("join reply: ok");
                boolean failed = state.startsWith("error") || state.startsWith("reconnecting")
                        || state.startsWith("stopped") || state.startsWith("join reply: error")
                        || (state.startsWith("system:") && state.indexOf("status=ok") < 0);
                if (subscribed) next = "live";
                else if (failed) next = "down";
                else next = "connecting";
                if (next.equals(rtState)) return;
                rtState = next;
                runOnUiThread(new Runnable() {
                    public void run() {
                        if (gone) return;
                        show();
                        if ("down".equals(rtState)) retryRealtime();
                    }
                });
            }
        };
    }

    /** After a drop, refresh the session and open a new socket, but not in a tight loop. */
    private void retryRealtime() {
        if (System.currentTimeMillis() - rtRetryAt < 30000) return;
        rtRetryAt = System.currentTimeMillis();
        stopRealtime();
        startRealtime();
    }

    private void stopRealtime() {
        if (rt != null) { rt.stop(); rt = null; }
        rtStarting = false;
        rtState = "";
    }

    private void createChannel() {
        if (Build.VERSION.SDK_INT < 26) return;
        NotificationManager nm = (NotificationManager) getSystemService(NOTIFICATION_SERVICE);
        if (nm.getNotificationChannel("requests") != null) return;
        NotificationChannel ch = new NotificationChannel("requests", "طلبات جديدة",
                NotificationManager.IMPORTANCE_HIGH);
        ch.setDescription("طلب جديد في تخصص ورشتك");
        nm.createNotificationChannel(ch);
    }

    private void notifyNew(String line) {
        try {
            NotificationManager nm = (NotificationManager) getSystemService(NOTIFICATION_SERVICE);
            Notification.Builder b = Build.VERSION.SDK_INT >= 26
                    ? new Notification.Builder(this, "requests") : new Notification.Builder(this);
            b.setContentTitle("طلب جديد").setContentText(line)
                    .setSmallIcon(android.R.drawable.ic_dialog_info).setAutoCancel(true);
            nm.notify(1, b.build());
        } catch (Throwable ignored) { }
    }

    @Override protected void onDestroy() {
        gone = true;
        stopRealtime();
        super.onDestroy();
    }

    private void logout() {
        prefs.edit().clear().apply();
        role = ""; email = ""; trade = ""; verified = false; rows = null; status = "";
        show();
    }
}
