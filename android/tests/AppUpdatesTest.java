package com.rizetngan.androidwificontrol.companion;

import java.io.IOException;
import org.json.JSONArray;
import org.json.JSONObject;
import java.nio.file.Files;
import java.nio.file.Paths;

final class AppUpdatesTest {
    private static final String ROOT = "https://github.com/rizetngan/android-wifi-control/releases/download/v";
    private static JSONObject release(String version) throws Exception {
        String name = "android-wifi-control-companion-" + version + ".apk";
        return new JSONObject().put("tag_name", "v" + version).put("prerelease", false).put("draft", false)
            .put("assets", new JSONArray().put(new JSONObject().put("name", name).put("state","uploaded")
                .put("browser_download_url", ROOT + version + "/" + name).put("size", 40000)));
    }
    private interface Check { void run() throws Exception; }
    private static void rejects(Check c) throws Exception {
        try { c.run(); } catch (IOException expected) { return; }
        throw new AssertionError("Accepted bad release");
    }
    private static void eq(Object got, Object expected) {
        if (!java.util.Objects.equals(got, expected)) throw new AssertionError("Expected "+expected+", got "+got);
    }
    public static void main(String[] args) throws Exception {
        eq(AppUpdates.readRelease(release("0.7.1"), "0.7.0"), "0.7.1");
        eq(AppUpdates.readRelease(release("0.7.0"), "0.7.0"), "");
        eq(AppUpdates.readRelease(release("0.7.0"), "0.8.0"), "");
        eq(AppUpdates.readRelease(release("0.10.0"), "0.9.9"), "0.10.0");
        eq(AppUpdates.apkUrl("0.7.1", "0.7.0"), ROOT + "0.7.1/android-wifi-control-companion-0.7.1.apk");
        eq(AppUpdates.apkUrl("0.7.1/extra", "0.7.0"), null);
        eq(AppUpdates.apkUrl("0.7.0", "0.7.0"), null);
        rejects(()->AppUpdates.readRelease(release("0.7.1").put("prerelease", true),"0.7.0"));
        rejects(()->AppUpdates.readRelease(release("0.7.1").put("draft", true),"0.7.0"));
        rejects(()->AppUpdates.readRelease(release("0.7.1").put("prerelease", "false"),"0.7.0"));
        rejects(()->AppUpdates.readRelease(release("0.7.1").put("tag_name", "0.7.1"),"0.7.0"));
        rejects(()->AppUpdates.readRelease(release("0.7.1").put("assets", new JSONArray()),"0.7.0"));
        JSONObject wrong = release("0.7.1");
        wrong.getJSONArray("assets").getJSONObject(0).put("browser_download_url","https://example.org/third-party.apk");
        rejects(()->AppUpdates.readRelease(wrong,"0.7.0"));
        JSONObject empty = release("0.7.1");
        empty.getJSONArray("assets").getJSONObject(0).put("size", 0);
        rejects(()->AppUpdates.readRelease(empty,"0.7.0"));
        JSONObject duplicate=release("0.7.1");
        duplicate.getJSONArray("assets").put(duplicate.getJSONArray("assets").getJSONObject(0));
        rejects(()->AppUpdates.readRelease(duplicate,"0.7.0"));
        eq(AppUpdates.shouldCheck(7_200_000, 0, true), true);
        eq(AppUpdates.shouldCheck(7_200_000, 7_199_999, true), false);
        eq(AppUpdates.shouldCheck(7_200_000, 7_200_001, true), true);
        eq(AppUpdates.shouldCheck(7_200_000, 5_400_001, false), false);
        eq(AppUpdates.shouldCheck(7_200_000, 5_400_000, false), true);
        eq(AppUpdates.shouldCheck(28_800_000, 7_200_000, true), true);
        if (args.length>0) {
            JSONObject official = new JSONObject(new String(Files.readAllBytes(Paths.get(args[0])), "UTF-8"));
            eq(AppUpdates.readRelease(official, "0.6.0"), "0.7.0");
            eq(AppUpdates.readRelease(official, "0.7.1"), "");
        }
        System.out.println("AppUpdates: release matching, valid APK, real v0.7.0 metadata, version and throttling passed");
    }
}
