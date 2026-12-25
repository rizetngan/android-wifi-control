package com.rizetngan.androidwificontrol.companion;

import org.json.JSONArray;
import org.json.JSONObject;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.net.URI;
import java.nio.charset.StandardCharsets;
import java.util.regex.Pattern;
import javax.net.ssl.HttpsURLConnection;

/** Checks official stable releases only; APK installation remains an Android user action. */
final class AppUpdates {
    private static final String REPO = "https://github.com/rizetngan/android-wifi-control";
    private static final String LATEST = "https://api.github.com/repos/rizetngan/android-wifi-control/releases/latest";
    private static final Pattern VERSION = Pattern.compile("(?:0|[1-9][0-9]{0,4})(?:\\.(?:0|[1-9][0-9]{0,4})){2}");
    private static final int MAX_METADATA = 128 * 1024;
    private static final long OK_INTERVAL = 6 * 60 * 60_000L;
    private static final long RETRY_INTERVAL = 30 * 60_000L;

    private AppUpdates() {}

    static boolean shouldCheck(long now, long last, boolean previousOk) {
        return last <= 0 || last > now || now - last >= (previousOk ? OK_INTERVAL : RETRY_INTERVAL);
    }

    static boolean newer(String candidate, String installed) {
        if (candidate == null || installed == null ||
            !VERSION.matcher(candidate).matches() || !VERSION.matcher(installed).matches()) return false;
        String[] a = candidate.split("\\."), b = installed.split("\\.");
        for (int i = 0; i < a.length; i++) {
            int order = Integer.compare(Integer.parseInt(a[i]), Integer.parseInt(b[i]));
            if (order != 0) return order > 0;
        }
        return false;
    }

    static String apkUrl(String candidate, String installed) {
        return newer(candidate, installed) ? downloadUrl(candidate) : null;
    }

    private static String filename(String version) { return "android-wifi-control-companion-" + version + ".apk"; }
    private static String downloadUrl(String version) { return REPO + "/releases/download/v" + version + "/" + filename(version); }

    // Return the stable version only when the official APK is present. Otherwise report
    // that the check failed, not that the old app is up to date.
    static String readRelease(JSONObject release, String installed) throws IOException {
        if (release == null || !Boolean.FALSE.equals(release.opt("draft")) ||
            !Boolean.FALSE.equals(release.opt("prerelease"))) throw new IOException("Not a stable release");
        String tag = release.optString("tag_name", "");
        if (!tag.startsWith("v") || !VERSION.matcher(tag.substring(1)).matches())
            throw new IOException("Invalid release version");
        String version = tag.substring(1);
        JSONArray assets = release.optJSONArray("assets");
        if (assets == null) throw new IOException("No release assets");
        int matches = 0;
        for (int i = 0; i < assets.length(); i++) {
            JSONObject asset = assets.optJSONObject(i);
            if (asset != null && filename(version).equals(asset.optString("name")) &&
                "uploaded".equals(asset.optString("state")) && asset.optLong("size") > 0 &&
                downloadUrl(version).equals(asset.optString("browser_download_url"))) matches++;
        }
        if (matches != 1) throw new IOException("No single official APK");
        return newer(version, installed) ? version : "";
    }

    static String check(String installed) throws Exception {
        HttpsURLConnection conn = (HttpsURLConnection) URI.create(LATEST).toURL().openConnection();
        conn.setInstanceFollowRedirects(false);
        conn.setUseCaches(false);
        conn.setConnectTimeout(4_000);
        conn.setReadTimeout(4_000);
        conn.setRequestProperty("Accept", "application/vnd.github+json");
        conn.setRequestProperty("User-Agent", "Android-WiFi-Control-Companion");
        try {
            if (conn.getResponseCode() != 200) throw new IOException("Release check failed");
            try (InputStream input = conn.getInputStream(); ByteArrayOutputStream body = new ByteArrayOutputStream()) {
                byte[] block = new byte[4096];
                int length;
                long deadline = android.os.SystemClock.elapsedRealtime() + 4500;
                while ((length = input.read(block)) != -1) {
                    if (body.size() + length > MAX_METADATA || android.os.SystemClock.elapsedRealtime() > deadline)
                        throw new IOException("Release response exceeds limits");
                    body.write(block, 0, length);
                }
                return readRelease(new JSONObject(new String(body.toByteArray(), StandardCharsets.UTF_8)), installed);
            }
        } finally { conn.disconnect(); }
    }
}
