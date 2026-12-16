package id.tragulus.cryopeta;

import android.app.Activity;
import android.app.AlertDialog;
import android.app.PendingIntent;
import android.app.ProgressDialog;
import android.content.Context;
import android.content.DialogInterface;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageInstaller;
import android.net.Uri;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.provider.Settings;
import android.widget.Toast;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Pembaruan otomatis: membaca rilis android-v<versi> di github.com/tragulus/cryopeta-app (feed Atom, tanpa batas API),
 * mengunduh cryopeta-<versi>.apk lalu memasangnya lewat PackageInstaller setelah pengguna setuju.
 */
final class Updater {
    static final String REPO = "tragulus/cryopeta-app";
    private static final Handler UI = new Handler(Looper.getMainLooper());
    private static boolean busy;

    static String versionName(Context c) {
        try { return c.getPackageManager().getPackageInfo(c.getPackageName(), 0).versionName; } catch (Exception e) { return "0"; }
    }

    static int cmp(String a, String b) {
        String[] x = a.split("\\."), y = b.split("\\.");
        for (int i = 0; i < Math.max(x.length, y.length); i++) {
            int p = i < x.length ? num(x[i]) : 0, q = i < y.length ? num(y[i]) : 0;
            if (p != q) return p < q ? -1 : 1;
        }
        return 0;
    }

    private static int num(String s) { try { return Integer.parseInt(s.replaceAll("\\D.*$", "")); } catch (Exception e) { return 0; } }

    /** Jarak cek otomatis dalam jam (Pengaturan › Pembaruan aplikasi); 0 = mati. */
    static void setHours(Context c, int h) {
        c.getSharedPreferences("upd", 0).edit().putInt("hours", Math.max(0, Math.min(h, 720))).apply();
    }

    /** Waktu cek terakhir yang berhasil (ms), 0 bila belum pernah. */
    static long lastCheck(Context c) { return c.getSharedPreferences("upd", 0).getLong("last", 0); }

    /** Saat aplikasi dibuka atau kembali ke depan: paling sering sekali per <jam> (bawaan 24). Cek yang gagal
     *  (tanpa internet) tidak dihitung; dicoba lagi paling cepat sejam kemudian. */
    static void autoCheck(Activity a) {
        SharedPreferences p = a.getSharedPreferences("upd", 0);
        int h = p.getInt("hours", 24);
        if (h <= 0) return;
        long now = System.currentTimeMillis();
        if (now - p.getLong("last", 0) < h * 3600000L) return;
        if (now - p.getLong("try", 0) < 3600000L) return;
        p.edit().putLong("try", now).apply();
        check(a, false);
    }

    static void check(final Activity a, final boolean manual) {
        if (busy) return;
        busy = true;
        if (manual) Toast.makeText(a, "Memeriksa pembaruan…", Toast.LENGTH_SHORT).show();
        new Thread(new Runnable() { public void run() {
            String latest = null, err = null;
            try { latest = latestVersion(); } catch (Exception e) { err = e.getMessage(); }
            final String v = latest, er = err;
            UI.post(new Runnable() { public void run() {
                busy = false;
                if (er == null) a.getSharedPreferences("upd", 0).edit().putLong("last", System.currentTimeMillis()).apply();
                if (a.isFinishing()) return;
                String cur = versionName(a);
                if (v != null && cmp(v, cur) > 0) offer(a, v, cur);
                else if (manual) Toast.makeText(a, er != null ? "Tidak bisa memeriksa pembaruan. Cek koneksi internet." : "CryoPeta " + cur + " sudah versi terbaru.", Toast.LENGTH_LONG).show();
            } });
        } }).start();
    }

    static String latestVersion() throws Exception {
        String feed = new String(get("https://github.com/" + REPO + "/releases.atom"), "UTF-8");
        Matcher m = Pattern.compile("/releases/tag/android-v([0-9]+(?:\\.[0-9]+)*)").matcher(feed);
        String best = null;
        while (m.find()) if (best == null || cmp(m.group(1), best) > 0) best = m.group(1);
        return best;
    }

    static byte[] get(String url) throws Exception {
        HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
        c.setConnectTimeout(15000); c.setReadTimeout(20000);
        c.setRequestProperty("User-Agent", "CryoPeta-Android");
        try (InputStream in = c.getInputStream()) {
            ByteArrayOutputStream o = new ByteArrayOutputStream();
            byte[] b = new byte[16384]; int n;
            while ((n = in.read(b)) > 0) o.write(b, 0, n);
            return o.toByteArray();
        } finally { c.disconnect(); }
    }

    static void offer(final Activity a, final String v, String cur) {
        new AlertDialog.Builder(a)
                .setTitle("CryoPeta " + v + " tersedia")
                .setMessage("Versi terpasang " + cur + ". Unduh dan pasang sekarang? Data sampel tetap aman di perangkat ini.\n\nCatatan perubahan: Panduan › Tentang › Yang baru (setelah diperbarui).")
                .setPositiveButton("Perbarui", new DialogInterface.OnClickListener() { public void onClick(DialogInterface d, int w) { download(a, v); } })
                .setNegativeButton("Nanti", null)
                .show();
    }

    static File apkFile(Context c, String v) {
        File d = new File(c.getCacheDir(), "update");
        d.mkdirs();
        return new File(d, "cryopeta-" + v + ".apk");
    }

    static void download(final Activity a, final String v) {
        if (Build.VERSION.SDK_INT >= 26 && !a.getPackageManager().canRequestPackageInstalls()) {
            new AlertDialog.Builder(a)
                    .setTitle("Izinkan pemasangan")
                    .setMessage("Agar CryoPeta bisa memperbarui dirinya, izinkan \"Instal aplikasi tak dikenal\" untuk CryoPeta, lalu kembali dan tekan Perbarui lagi.")
                    .setPositiveButton("Buka pengaturan", new DialogInterface.OnClickListener() { public void onClick(DialogInterface d, int w) {
                        try { a.startActivity(new Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:" + a.getPackageName()))); }
                        catch (Exception e) { Toast.makeText(a, "Buka Pengaturan › Aplikasi › CryoPeta › Instal aplikasi tak dikenal", Toast.LENGTH_LONG).show(); }
                    } })
                    .setNegativeButton("Batal", null).show();
            return;
        }
        final ProgressDialog pd = new ProgressDialog(a);
        pd.setTitle("Mengunduh CryoPeta " + v);
        pd.setProgressStyle(ProgressDialog.STYLE_HORIZONTAL);
        pd.setIndeterminate(true);
        pd.setCancelable(false);
        pd.show();
        new Thread(new Runnable() { public void run() {
            final File f = apkFile(a, v);
            String err = null;
            try {
                File tmp = new File(f.getPath() + ".part");
                HttpURLConnection c = (HttpURLConnection) new URL("https://github.com/" + REPO + "/releases/download/android-v" + v + "/cryopeta-" + v + ".apk").openConnection();
                c.setConnectTimeout(15000); c.setReadTimeout(30000);
                c.setRequestProperty("User-Agent", "CryoPeta-Android");
                final int total = c.getContentLength();
                try (InputStream in = c.getInputStream(); OutputStream o = new FileOutputStream(tmp)) {
                    byte[] b = new byte[65536]; int n; long got = 0;
                    while ((n = in.read(b)) > 0) {
                        o.write(b, 0, n); got += n;
                        if (total > 0) { final int pct = (int) (got * 100 / total); UI.post(new Runnable() { public void run() { pd.setIndeterminate(false); pd.setMax(100); pd.setProgress(pct); } }); }
                    }
                } finally { c.disconnect(); }
                if (total > 0 && tmp.length() != total) throw new Exception("unduhan tidak lengkap");
                if (!tmp.renameTo(f)) throw new Exception("tidak bisa menyimpan berkas");
            } catch (Exception e) { err = e.getMessage(); }
            final String er = err;
            UI.post(new Runnable() { public void run() {
                try { pd.dismiss(); } catch (Exception ignored) {}
                if (er != null) Toast.makeText(a, "Unduhan gagal: " + er, Toast.LENGTH_LONG).show();
                else install(a, f);
            } });
        } }).start();
    }

    static void install(Activity a, File apk) {
        try {
            PackageInstaller pi = a.getPackageManager().getPackageInstaller();
            PackageInstaller.SessionParams sp = new PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL);
            sp.setAppPackageName(a.getPackageName());
            int id = pi.createSession(sp);
            PackageInstaller.Session s = pi.openSession(id);
            try (InputStream in = new FileInputStream(apk); OutputStream o = s.openWrite("cryopeta.apk", 0, apk.length())) {
                byte[] b = new byte[65536]; int n;
                while ((n = in.read(b)) > 0) o.write(b, 0, n);
                s.fsync(o);
            }
            Intent i = new Intent(a, InstallReceiver.class);
            int flags = PendingIntent.FLAG_UPDATE_CURRENT | (Build.VERSION.SDK_INT >= 31 ? 0x02000000 /* FLAG_MUTABLE */ : 0);
            PendingIntent p = PendingIntent.getBroadcast(a, id, i, flags);
            s.commit(p.getIntentSender());
            s.close();
        } catch (Exception e) {
            Toast.makeText(a, "Pemasangan gagal: " + e.getMessage(), Toast.LENGTH_LONG).show();
        }
    }
}
