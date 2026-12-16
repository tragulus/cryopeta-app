package id.tragulus.cryopeta;

import android.Manifest;
import android.app.Activity;
import android.content.ContentValues;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Environment;
import android.os.Handler;
import android.os.Looper;
import android.print.PrintAttributes;
import android.print.PrintDocumentAdapter;
import android.print.PrintManager;
import android.provider.MediaStore;
import android.util.Base64;
import android.webkit.JavascriptInterface;
import android.webkit.PermissionRequest;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.Toast;

import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.Map;

/**
 * CryoPeta untuk Android: WebView yang memuat aplikasi web yang sama (assets/index.html) dari asal
 * https://appassets.androidplatform.net, jadi localStorage, kamera dan fetch ke Google Apps Script berlaku seperti di Chrome.
 * Jembatan JS "CryoAndroid": saveFile, shareFile, print, checkUpdate, setUpdateHours, lastUpdateCheck, version.
 */
public class MainActivity extends Activity {
    static final String HOST = "appassets.androidplatform.net";
    static final String BASE = "https://" + HOST + "/";
    private static final int REQ_FILE = 11, REQ_CAM_WEB = 21, REQ_CAM_FILE = 22, REQ_STORAGE = 23;

    WebView web;
    private ValueCallback<Uri[]> fileCb;
    private WebChromeClient.FileChooserParams fileParams;
    private Uri camOut;
    private PermissionRequest pendingWebPerm;
    private final Handler ui = new Handler(Looper.getMainLooper());

    @Override
    protected void onCreate(Bundle b) {
        super.onCreate(b);
        if (Build.VERSION.SDK_INT >= 19) WebView.setWebContentsDebuggingEnabled((getApplicationInfo().flags & 2) != 0);
        web = new WebView(this);
        web.setBackgroundColor(0xFF0B1B33);
        setContentView(web);
        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setDatabaseEnabled(true);
        s.setMediaPlaybackRequiresUserGesture(false);
        s.setAllowFileAccess(false);
        s.setAllowContentAccess(true);
        s.setSupportMultipleWindows(false);
        s.setTextZoom(100);
        s.setUserAgentString(s.getUserAgentString() + " CryoPetaAndroid/" + Updater.versionName(this));
        web.addJavascriptInterface(new Bridge(), "CryoAndroid");
        web.setWebViewClient(new Client());
        web.setWebChromeClient(new Chrome());
        if (b != null) web.restoreState(b);
        else web.loadUrl(BASE + "index.html" + linkHash(getIntent()));
    }

    @Override protected void onSaveInstanceState(Bundle o) { super.onSaveInstanceState(o); web.saveState(o); }

    @Override
    protected void onNewIntent(Intent i) {
        super.onNewIntent(i);
        String h = linkHash(i);
        if (h.length() > 0) web.evaluateJavascript("window.cryoOpenLink&&cryoOpenLink(" + jsStr(h) + ")", null);
    }

    /** "#k=<id>" dari tautan QR kotak yang membuka aplikasi ini. */
    static String linkHash(Intent i) {
        Uri u = i == null ? null : i.getData();
        if (u == null || u.getFragment() == null) return "";
        String f = u.getFragment();
        return f.matches("(k|kotak)=[A-Za-z0-9_-]{3,16}") ? "#" + f : "";
    }

    @Override
    public void onBackPressed() {
        web.evaluateJavascript("window.__cryoBack?String(!!__cryoBack()):'false'", new ValueCallback<String>() {
            @Override public void onReceiveValue(String v) { if (!"\"true\"".equals(v)) moveTaskToBack(true); }
        });
    }

    /** Buka/kembali: cek pembaruan (dibatasi jadwal) dan beri tahu aplikasi web agar sinkron Google. */
    @Override protected void onResume() {
        super.onResume();
        web.onResume();
        web.evaluateJavascript("window.cryoLife&&cryoLife(1)", null);
        Updater.autoCheck(this);
    }

    /** Ke latar belakang/tutup: aplikasi web mengirim perubahan yang belum tersinkron. */
    @Override protected void onPause() {
        web.evaluateJavascript("window.cryoLife&&cryoLife(0)", null);
        web.onPause();
        super.onPause();
    }

    static String jsStr(String s) {
        StringBuilder o = new StringBuilder("\"");
        for (char c : s.toCharArray()) {
            if (c == '"' || c == '\\') o.append('\\').append(c);
            else if (c < 32 || c == 0x2028 || c == 0x2029) o.append(String.format("\\u%04x", (int) c));
            else o.append(c);
        }
        return o.append('"').toString();
    }

    void toast(final String m) { ui.post(new Runnable() { public void run() { Toast.makeText(MainActivity.this, m, Toast.LENGTH_LONG).show(); } }); }

    // ------------------------------------------------------------------ pemuatan aset
    class Client extends WebViewClient {
        @Override
        public WebResourceResponse shouldInterceptRequest(WebView v, WebResourceRequest r) {
            Uri u = r.getUrl();
            if (!HOST.equals(u.getHost())) return null;
            String p = u.getPath() == null ? "" : u.getPath();
            if (p.equals("/") || p.isEmpty()) p = "/index.html";
            Map<String, String> h = new HashMap<>();
            h.put("Cache-Control", "no-cache");
            try {
                InputStream in = getAssets().open(p.substring(1));
                return new WebResourceResponse(mime(p), mime(p).startsWith("text/") ? "utf-8" : null, 200, "OK", h, in);
            } catch (IOException e) {
                return new WebResourceResponse("text/plain", "utf-8", 404, "Not Found", h, null);
            }
        }

        @Override
        public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) {
            Uri u = r.getUrl();
            if (HOST.equals(u.getHost())) return false;
            String h = u.getFragment() != null && u.getFragment().matches("(k|kotak)=[A-Za-z0-9_-]{3,16}")
                    && "tragulus.github.io".equals(u.getHost()) ? "#" + u.getFragment() : "";
            if (h.length() > 0) { v.evaluateJavascript("window.cryoOpenLink&&cryoOpenLink(" + jsStr(h) + ")", null); return true; }
            try { startActivity(new Intent(Intent.ACTION_VIEW, u)); } catch (Exception e) { toast("Tidak ada aplikasi untuk membuka tautan ini"); }
            return true;
        }
    }

    static String mime(String p) {
        String l = p.toLowerCase();
        if (l.endsWith(".html")) return "text/html";
        if (l.endsWith(".js")) return "text/javascript";
        if (l.endsWith(".css")) return "text/css";
        if (l.endsWith(".json") || l.endsWith(".webmanifest")) return "application/json";
        if (l.endsWith(".png")) return "image/png";
        if (l.endsWith(".svg")) return "image/svg+xml";
        if (l.endsWith(".pdf")) return "application/pdf";
        return "application/octet-stream";
    }

    // ------------------------------------------------------------------ kamera dan pilih berkas
    class Chrome extends WebChromeClient {
        @Override
        public void onPermissionRequest(final PermissionRequest req) {
            ui.post(new Runnable() { public void run() {
                boolean wantsCam = false;
                for (String r : req.getResources()) if (PermissionRequest.RESOURCE_VIDEO_CAPTURE.equals(r)) wantsCam = true;
                if (!wantsCam) { req.deny(); return; }
                if (hasCam()) req.grant(new String[]{PermissionRequest.RESOURCE_VIDEO_CAPTURE});
                else { pendingWebPerm = req; requestPermissions(new String[]{Manifest.permission.CAMERA}, REQ_CAM_WEB); }
            } });
        }

        @Override
        public boolean onShowFileChooser(WebView v, ValueCallback<Uri[]> cb, FileChooserParams p) {
            if (fileCb != null) fileCb.onReceiveValue(null);
            fileCb = cb; fileParams = p;
            if (isImage(p) && !hasCam() && Build.VERSION.SDK_INT >= 23) {
                requestPermissions(new String[]{Manifest.permission.CAMERA}, REQ_CAM_FILE);
                return true;
            }
            openChooser();
            return true;
        }
    }

    boolean hasCam() { return Build.VERSION.SDK_INT < 23 || checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED; }

    static boolean isImage(WebChromeClient.FileChooserParams p) {
        if (p == null || p.getAcceptTypes() == null) return false;
        for (String t : p.getAcceptTypes()) if (t != null && t.startsWith("image")) return true;
        return false;
    }

    void openChooser() {
        Intent pick = new Intent(Intent.ACTION_GET_CONTENT);
        pick.addCategory(Intent.CATEGORY_OPENABLE);
        boolean img = isImage(fileParams);
        pick.setType(img ? "image/*" : "*/*");
        Intent chooser = Intent.createChooser(pick, img ? "Pilih foto" : "Pilih berkas");
        camOut = null;
        if (img && hasCam()) {
            try {
                File dir = new File(getCacheDir(), "share");
                dir.mkdirs();
                File f = new File(dir, "foto-" + System.currentTimeMillis() + ".jpg");
                camOut = FileShareProvider.uriFor(f);
                Intent cam = new Intent(MediaStore.ACTION_IMAGE_CAPTURE);
                cam.putExtra(MediaStore.EXTRA_OUTPUT, camOut);
                cam.addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION | Intent.FLAG_GRANT_READ_URI_PERMISSION);
                if (cam.resolveActivity(getPackageManager()) != null)
                    chooser.putExtra(Intent.EXTRA_INITIAL_INTENTS, new Intent[]{cam});
                else camOut = null;
            } catch (Exception e) { camOut = null; }
        }
        try { startActivityForResult(chooser, REQ_FILE); }
        catch (Exception e) { if (fileCb != null) fileCb.onReceiveValue(null); fileCb = null; toast("Tidak bisa membuka pemilih berkas"); }
    }

    @Override
    protected void onActivityResult(int req, int res, Intent data) {
        super.onActivityResult(req, res, data);
        if (req != REQ_FILE || fileCb == null) return;
        Uri[] out = null;
        if (res == RESULT_OK) {
            if (data != null && data.getClipData() != null) {
                ArrayList<Uri> l = new ArrayList<>();
                for (int i = 0; i < data.getClipData().getItemCount(); i++) l.add(data.getClipData().getItemAt(i).getUri());
                out = l.toArray(new Uri[0]);
            } else if (data != null && data.getData() != null) out = new Uri[]{data.getData()};
            else if (camOut != null) out = new Uri[]{camOut};
        }
        fileCb.onReceiveValue(out);
        fileCb = null;
    }

    @Override
    public void onRequestPermissionsResult(int req, String[] perms, int[] res) {
        boolean ok = res.length > 0 && res[0] == PackageManager.PERMISSION_GRANTED;
        if (req == REQ_CAM_WEB && pendingWebPerm != null) {
            if (ok) pendingWebPerm.grant(new String[]{PermissionRequest.RESOURCE_VIDEO_CAPTURE});
            else pendingWebPerm.deny();
            pendingWebPerm = null;
        } else if (req == REQ_CAM_FILE && fileCb != null) openChooser();
        else if (req == REQ_STORAGE && !ok) toast("Izin penyimpanan ditolak; berkas tidak tersimpan");
    }

    // ------------------------------------------------------------------ jembatan JS
    File flutterDb() { return new File(new File(getFilesDir().getParentFile(), "app_flutter"), "cryopeta-data.json"); }

    class Bridge {
        @JavascriptInterface
        public String version() { return Updater.versionName(MainActivity.this); }

        /** Data dari CryoPeta 0.23.0 (Flutter) yang terpasang sebelumnya: {db, prefs}, atau "" bila tidak ada. */
        @JavascriptInterface
        public String flutterData() {
            File f = flutterDb();
            if (!f.isFile()) return "";
            try {
                InputStream in = new java.io.FileInputStream(f);
                java.io.ByteArrayOutputStream bo = new java.io.ByteArrayOutputStream();
                byte[] buf = new byte[65536]; int n;
                while ((n = in.read(buf)) > 0) bo.write(buf, 0, n);
                in.close();
                org.json.JSONObject o = new org.json.JSONObject();
                o.put("db", new String(bo.toByteArray(), "UTF-8"));
                org.json.JSONObject p = new org.json.JSONObject();
                for (Map.Entry<String, ?> e : getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE).getAll().entrySet()) {
                    if (e.getKey().startsWith("flutter.") && e.getValue() instanceof String) p.put(e.getKey().substring(8), e.getValue());
                }
                o.put("prefs", p);
                return o.toString();
            } catch (Exception e) { return ""; }
        }

        /** Tandai data Flutter sudah dipindah, supaya tidak dimuat ulang. */
        @JavascriptInterface
        public void flutterDone() {
            File f = flutterDb();
            if (f.isFile()) f.renameTo(new File(f.getPath() + ".dipindah"));
        }

        @JavascriptInterface
        public void setUpdateHours(int h) { Updater.setHours(MainActivity.this, h); }

        @JavascriptInterface
        public String lastUpdateCheck() { return String.valueOf(Updater.lastCheck(MainActivity.this)); }

        @JavascriptInterface
        public void checkUpdate(final boolean manual) { ui.post(new Runnable() { public void run() { Updater.check(MainActivity.this, manual); } }); }

        /** Simpan ke Download/CryoPeta. Mengembalikan pesan untuk toast. */
        @JavascriptInterface
        public String saveFile(String name, String mime, String b64) {
            String safe = name.replaceAll("[\\\\/:*?\"<>|]+", "_");
            try {
                byte[] bytes = Base64.decode(b64, Base64.DEFAULT);
                if (Build.VERSION.SDK_INT >= 29) {
                    ContentValues cv = new ContentValues();
                    cv.put(MediaStore.MediaColumns.DISPLAY_NAME, safe);
                    cv.put(MediaStore.MediaColumns.MIME_TYPE, mime);
                    cv.put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS + "/CryoPeta");
                    Uri u = getContentResolver().insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, cv);
                    if (u == null) throw new IOException("MediaStore");
                    try (OutputStream o = getContentResolver().openOutputStream(u)) { o.write(bytes); }
                } else {
                    if (checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED) {
                        ui.post(new Runnable() { public void run() { requestPermissions(new String[]{Manifest.permission.WRITE_EXTERNAL_STORAGE}, REQ_STORAGE); } });
                        return "Izinkan penyimpanan, lalu ulangi.";
                    }
                    File dir = new File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS), "CryoPeta");
                    dir.mkdirs();
                    try (FileOutputStream o = new FileOutputStream(new File(dir, safe))) { o.write(bytes); }
                }
                return "Tersimpan di Download/CryoPeta: " + safe;
            } catch (Exception e) {
                return "Gagal menyimpan " + safe + ": " + e.getMessage();
            }
        }

        /** Bagikan satu berkas lewat menu bagikan Android (mis. ke Google Drive). */
        @JavascriptInterface
        public boolean shareFile(String name, String mime, String b64, String title) {
            try {
                File dir = new File(getCacheDir(), "share");
                dir.mkdirs();
                File f = new File(dir, name.replaceAll("[\\\\/:*?\"<>|]+", "_"));
                try (FileOutputStream o = new FileOutputStream(f)) { o.write(Base64.decode(b64, Base64.DEFAULT)); }
                Uri u = FileShareProvider.uriFor(f);
                final Intent i = new Intent(Intent.ACTION_SEND);
                i.setType(mime);
                i.putExtra(Intent.EXTRA_STREAM, u);
                if (title != null && title.length() > 0) i.putExtra(Intent.EXTRA_SUBJECT, title);
                i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
                final String t = title == null || title.isEmpty() ? "Bagikan" : title;
                ui.post(new Runnable() { public void run() { startActivity(Intent.createChooser(i, t)); } });
                return true;
            } catch (Exception e) {
                toast("Gagal membagikan: " + e.getMessage());
                return false;
            }
        }

        @JavascriptInterface
        public void print(final String title) { ui.post(new Runnable() { public void run() { doPrint(title); } }); }
    }

    void doPrint(String title) {
        PrintManager pm = (PrintManager) getSystemService(Context.PRINT_SERVICE);
        final PrintDocumentAdapter inner = web.createPrintDocumentAdapter(title);
        PrintDocumentAdapter a = new PrintDocumentAdapter() {
            @Override public void onStart() { inner.onStart(); }
            @Override public void onLayout(PrintAttributes o, PrintAttributes n, android.os.CancellationSignal c, LayoutResultCallback cb, Bundle x) { inner.onLayout(o, n, c, cb, x); }
            @Override public void onWrite(android.print.PageRange[] p, android.os.ParcelFileDescriptor d, android.os.CancellationSignal c, WriteResultCallback cb) { inner.onWrite(p, d, c, cb); }
            @Override public void onFinish() {
                inner.onFinish();
                web.evaluateJavascript("dispatchEvent(new Event('afterprint'))", null);
            }
        };
        try {
            pm.print(title, a, new PrintAttributes.Builder().setMediaSize(PrintAttributes.MediaSize.ISO_A4).build());
        } catch (Exception e) {
            toast("Gagal membuka cetak: " + e.getMessage());
            web.evaluateJavascript("dispatchEvent(new Event('afterprint'))", null);
        }
    }

    @Override
    protected void onDestroy() {
        if (web != null) { web.destroy(); web = null; }
        super.onDestroy();
    }

}
