package com.example.pdf_reader;

import android.app.Activity;
import android.content.Intent;
import android.net.Uri;
import android.provider.OpenableColumns;

import androidx.annotation.NonNull;

import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * 主 Activity —— 处理 SAF（Storage Access Framework）文件选择与读取。
 *
 * 用 SAF 而不是存储权限：用户逐个授权，不申请 READ_EXTERNAL_STORAGE，
 * 隐私上更合规。授权后可通过 takePersistableUriPermission 长期持有。
 */
public class MainActivity extends FlutterActivity {

    private static final String CHANNEL = "pdf_reader/import";
    private static final int PICK_PDF = 1001;

    private MethodChannel.Result pendingResult;
    private ActivityResultHolder holder;

    @Override
    public void configureFlutterEngine(@NonNull FlutterEngine flutterEngine) {
        super.configureFlutterEngine(flutterEngine);

        holder = new ActivityResultHolder(this);

        new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), CHANNEL)
                .setMethodCallHandler(new MethodChannel.MethodCallHandler() {
                    @Override
                    public void onMethodCall(@NonNull MethodCall call, @NonNull MethodChannel.Result result) {
                        switch (call.method) {
                            case "pickFiles":
                                pickFiles(result);
                                break;
                            case "readBytes":
                                readBytes(call, result);
                                break;
                            case "translate":
                                translate(call, result);
                                break;
                            default:
                                result.notImplemented();
                        }
                    }
                });
    }

    /** 打开系统文件选择器 */
    private void pickFiles(MethodChannel.Result result) {
        if (pendingResult != null) {
            result.error("busy", "已有选择器在运行", null);
            return;
        }
        pendingResult = result;

        Intent intent = new Intent(Intent.ACTION_OPEN_DOCUMENT);
        intent.addCategory(Intent.CATEGORY_OPENABLE);
        intent.setType("application/pdf");
        intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION
                | Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION);

        try {
            holder.startActivityForResult(intent, PICK_PDF);
        } catch (Exception e) {
            pendingResult = null;
            result.error("picker_failed", e.getMessage(), null);
        }
    }

    /** 读取 content:// URI 的字节内容 */
    private void readBytes(MethodCall call, MethodChannel.Result result) {
        String uri = call.argument("uri");
        if (uri == null) {
            result.error("no_uri", "缺少 uri", null);
            return;
        }
        try {
            byte[] data = readAll(Uri.parse(uri));
            result.success(data);
        } catch (Exception e) {
            result.error("read_failed", e.getMessage(), null);
        }
    }

    /**
     * 翻译请求（放到后台线程，避免阻塞 UI 线程）。
     *
     * 网络请求走 Android 原生 HttpURLConnection，详见 HttpBridge 的说明。
     */
    private void translate(MethodCall call, MethodChannel.Result result) {
        final String provider = call.argument("provider");
        final String text = call.argument("text");
        final String toLang = call.argument("to");
        final String googleTo = call.argument("googleTo");
        final String baseUrl = call.argument("baseUrl");
        final String model = call.argument("model");
        final String apiKey = call.argument("apiKey");
        final String targetLabel = call.argument("targetLabel");

        if (text == null || text.trim().isEmpty()) {
            result.error("empty_text", "没有可翻译的文字", null);
            return;
        }

        new Thread(new Runnable() {
            @Override
            public void run() {
                try {
                    String body;
                    if ("bing".equals(provider)) {
                        body = HttpBridge.translateWithBing(text, toLang);
                    } else if ("google".equals(provider)) {
                        body = HttpBridge.translateWithGoogle(text, googleTo);
                    } else if ("custom".equals(provider)) {
                        body = HttpBridge.translateWithOpenAi(text, baseUrl, model, apiKey,
                                targetLabel == null ? "中文" : targetLabel);
                    } else {
                        result.error("bad_provider", "未知的翻译源：" + provider, null);
                        return;
                    }
                    result.success(body);
                } catch (Exception e) {
                    String msg = e.getMessage();
                    if (msg == null || msg.isEmpty()) {
                        msg = e.getClass().getSimpleName();
                    }
                    result.error("translate_failed", msg, null);
                }
            }
        }, "pdf-translate").start();
    }

    private byte[] readAll(Uri uri) throws Exception {
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        try (InputStream in = getContentResolver().openInputStream(uri)) {
            if (in == null) throw new IllegalStateException("无法打开 URI");
            byte[] buf = new byte[16 * 1024];
            int n;
            while ((n = in.read(buf)) > 0) {
                out.write(buf, 0, n);
            }
        }
        return out.toByteArray();
    }

    @Override
    protected void onActivityResult(int requestCode, int resultCode, Intent data) {
        super.onActivityResult(requestCode, resultCode, data);

        if (requestCode != PICK_PDF) {
            return;
        }
        if (pendingResult == null) {
            return;
        }
        MethodChannel.Result result = pendingResult;
        pendingResult = null;

        if (resultCode != Activity.RESULT_OK || data == null || data.getData() == null) {
            result.success(new ArrayList<>());  // 用户取消
            return;
        }

        Uri uri = data.getData();
        try {
            // 长期持有授权，避免下次打开失效
            getContentResolver().takePersistableUriPermission(
                    uri, Intent.FLAG_GRANT_READ_URI_PERMISSION);
        } catch (Exception ignored) {
            // 有些提供方不支持持久化授权，忽略
        }

        String name = queryDisplayName(uri);
        long size = querySize(uri);

        Map<String, Object> item = new HashMap<>();
        item.put("uri", uri.toString());
        item.put("name", name);
        item.put("size", size);

        List<Map<String, Object>> list = new ArrayList<>();
        list.add(item);
        result.success(list);
    }

    private String queryDisplayName(Uri uri) {
        String name = null;
        try (android.database.Cursor c =
                     getContentResolver().query(uri, null, null, null, null)) {
            if (c != null && c.moveToFirst()) {
                int idx = c.getColumnIndex(OpenableColumns.DISPLAY_NAME);
                if (idx >= 0) name = c.getString(idx);
            }
        } catch (Exception ignored) {
        }
        if (name == null) {
            name = uri.getLastPathSegment();
            if (name == null) name = "document.pdf";
        }
        return name;
    }

    private long querySize(Uri uri) {
        try (android.database.Cursor c =
                     getContentResolver().query(uri, null, null, null, null)) {
            if (c != null && c.moveToFirst()) {
                int idx = c.getColumnIndex(OpenableColumns.SIZE);
                if (idx >= 0) {
                    long s = c.getLong(idx);
                    if (s > 0) return s;
                }
            }
        } catch (Exception ignored) {
        }
        return -1;
    }

    /** 简单的 Activity Result 转发（避免依赖 androidx.activity 的新 API） */
    static class ActivityResultHolder {
        private final Activity activity;

        ActivityResultHolder(Activity activity) {
            this.activity = activity;
        }

        void startActivityForResult(Intent intent, int code) {
            activity.startActivityForResult(intent, code);
        }
    }
}
