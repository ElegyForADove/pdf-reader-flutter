package com.example.pdf_reader;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;

import java.io.BufferedReader;
import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * 原生 HTTP 通道。
 *
 * 为什么不直接用 Dart 的 dart:io HttpClient：
 * 实测在部分 Android 设备上，Dart HttpClient 走 BoringSSL 的会话复用路径会与
 * bing.com 的风控策略冲突，导致请求一律失败；而同一台设备上用 Android 标准库
 * HttpURLConnection（OkHttp 之外的另一条实现路径）却能稳定成功。
 * 因此把网络请求下沉到原生，Dart 侧只保留业务逻辑（分块、解析、缓存）。
 */
class HttpBridge {

    private static final String UA_DESKTOP =
            "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
                    + "(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36";

    /** Bing 网页翻译：单块上限 900 字符（实测 1500 会返回 statusCode 400）。 */
    private static final int BING_CHUNK_LIMIT = 900;

    private static final Pattern TOKEN_PATTERN = Pattern.compile(
            "params_AbusePreventionHelper\\s*=\\s*\\[(\\d+),\"([^\"]+)\"");
    private static final Pattern IG_PATTERN = Pattern.compile("IG:\"([A-Fa-f0-9]+)\"");
    private static final Pattern IID_PATTERN = Pattern.compile("data-iid=\"([^\"]+)\"");

    /** 会话 Cookie（Bing 需要带上 _EDGE_S 等才能稳定通过校验）。 */
    private static String bingCookies = "";

    /** 上次成功取到的令牌（key/token/ig/iid），过期后可刷新。 */
    private static String[] bingTokens = null;

    static class HttpResult {
        final int status;
        final String body;
        final Map<String, String> headers;

        HttpResult(int status, String body, Map<String, String> headers) {
            this.status = status;
            this.body = body;
            this.headers = headers;
        }
    }

    /**
     * 执行一次 HTTP 请求。
     *
     * @param method  GET / POST
     * @param url     完整地址
     * @param headers 请求头
     * @param body    POST 请求体（UTF-8），可为 null
     * @param timeoutMs 超时（毫秒）
     */
    static HttpResult request(String method, String url,
                              Map<String, String> headers,
                              @Nullable String body,
                              int timeoutMs) throws Exception {
        HttpURLConnection conn = (HttpURLConnection) new URL(url).openConnection();
        try {
            conn.setRequestMethod(method);
            conn.setConnectTimeout(timeoutMs);
            conn.setReadTimeout(timeoutMs);
            conn.setInstanceFollowRedirects(true);
            conn.setUseCaches(false);
            conn.setRequestProperty("User-Agent", UA_DESKTOP);
            conn.setRequestProperty("Accept-Language", "en-US,en;q=0.9");
            if (headers != null) {
                for (Map.Entry<String, String> e : headers.entrySet()) {
                    if (e.getValue() != null) {
                        conn.setRequestProperty(e.getKey(), e.getValue());
                    }
                }
            }

            if (body != null) {
                conn.setDoOutput(true);
                byte[] payload = body.getBytes(StandardCharsets.UTF_8);
                conn.setFixedLengthStreamingMode(payload.length);
                OutputStream os = conn.getOutputStream();
                try {
                    os.write(payload);
                    os.flush();
                } finally {
                    os.close();
                }
            }

            int status = conn.getResponseCode();
            InputStream in = (status >= 200 && status < 400)
                    ? conn.getInputStream()
                    : conn.getErrorStream();
            String text = in == null ? "" : readAll(in);

            Map<String, String> respHeaders = new HashMap<>();
            for (Map.Entry<String, List<String>> e : conn.getHeaderFields().entrySet()) {
                if (e.getKey() != null && !e.getValue().isEmpty()) {
                    respHeaders.put(e.getKey(), e.getValue().get(0));
                }
            }
            return new HttpResult(status, text, respHeaders);
        } finally {
            conn.disconnect();
        }
    }

    private static String readAll(InputStream in) throws Exception {
        try (BufferedReader reader = new BufferedReader(
                new InputStreamReader(in, StandardCharsets.UTF_8))) {
            StringBuilder sb = new StringBuilder();
            char[] buf = new char[8192];
            int n;
            while ((n = reader.read(buf)) != -1) {
                sb.append(buf, 0, n);
            }
            return sb.toString();
        }
    }

    /** 读取并记住 Bing 会话 Cookie。 */
    private static void rememberCookies(HttpResult res) {
        Map<String, String> raw = new HashMap<>();
        for (Map.Entry<String, String> e : res.headers.entrySet()) {
            if (e.getKey() != null && e.getKey().equalsIgnoreCase("Set-Cookie")) {
                raw.put(e.getKey(), e.getValue());
            }
        }
        // HttpURLConnection 会把多个 Set-Cookie 合并成一行，用逗号分隔；
        // 这里按 "; " 之外的逗号拆开，保留第一段 name=value。
        String joined = raw.values().iterator().next();
        StringBuilder sb = new StringBuilder();
        for (String part : joined.split(",(?=MUID|_EDGE|SRCH|_SS)")) {
            String first = part.split(";")[0].trim();
            int eq = first.indexOf('=');
            if (eq > 0) {
                if (sb.length() > 0) sb.append("; ");
                sb.append(first);
            }
        }
        if (sb.length() > 0) {
            bingCookies = sb.toString();
        }
    }

    /** 取 Bing 令牌（带缓存与刷新）。 */
    private static String[] ensureBingTokens(boolean forceRefresh) throws Exception {
        if (!forceRefresh && bingTokens != null) {
            return bingTokens;
        }
        HttpResult res = request("GET", "https://www.bing.com/translator", null, null, 15000);
        if (res.status != 200) {
            throw new IllegalStateException("访问 Bing 翻译页失败（HTTP " + res.status + "）");
        }
        rememberCookies(res);

        Matcher m = TOKEN_PATTERN.matcher(res.body);
        Matcher igm = IG_PATTERN.matcher(res.body);
        Matcher iidm = IID_PATTERN.matcher(res.body);
        if (!m.find() || !igm.find()) {
            throw new IllegalStateException("未能从 Bing 翻译页取得令牌（可能被风控拦截）");
        }
        String iid = iidm.find() ? iidm.group(1) : "translator.5023";
        bingTokens = new String[]{m.group(1), m.group(2), igm.group(1), iid};
        return bingTokens;
    }

    /** 用 Bing 网页翻译接口翻译一段文本。 */
    static String translateWithBing(String text, String toLang) throws Exception {
        String[] tokens = ensureBingTokens(false);
        try {
            return bingRequest(text, toLang, tokens);
        } catch (IllegalStateException first) {
            // 令牌可能过期：强制刷新后重试一次
            tokens = ensureBingTokens(true);
            return bingRequest(text, toLang, tokens);
        }
    }

    private static String bingRequest(String text, String toLang, String[] tokens) throws Exception {
        Map<String, String> headers = new HashMap<>();
        headers.put("Content-Type", "application/x-www-form-urlencoded");
        headers.put("Referer", "https://www.bing.com/translator");
        headers.put("Origin", "https://www.bing.com");
        if (bingCookies != null && !bingCookies.isEmpty()) {
            headers.put("Cookie", bingCookies);
        }

        String form = "fromLang=auto-detect"
                + "&text=" + urlEncode(text)
                + "&to=" + urlEncode(toLang)
                + "&token=" + urlEncode(tokens[1])
                + "&key=" + urlEncode(tokens[0])
                + "&tryFetchingGenderDebiasedTranslations=true";

        String url = "https://www.bing.com/ttranslatev3?isVertical=1&&IG="
                + tokens[2] + "&IID=" + tokens[3];
        HttpResult res = request("POST", url, headers, form, 20000);
        if (res.status != 200) {
            throw new IllegalStateException("Bing 翻译请求失败（HTTP " + res.status + "）："
                    + res.body.substring(0, Math.min(200, res.body.length())));
        }
        return res.body;
    }

    /** Google 免费接口（作为兜底）。 */
    static String translateWithGoogle(String text, String googleToCode) throws Exception {
        Map<String, String> headers = new HashMap<>();
        headers.put("Referer", "https://translate.google.com/");
        String url = "https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl="
                + urlEncode(googleToCode) + "&dt=t&q=" + urlEncode(text);
        HttpResult res = request("GET", url, headers, null, 15000);
        if (res.status != 200) {
            throw new IllegalStateException("Google 翻译失败（HTTP " + res.status + "）");
        }
        return res.body;
    }

    /** OpenAI 兼容接口（自定义翻译源）。 */
    static String translateWithOpenAi(String text, String baseUrl, String model,
                                      String apiKey, String targetLabel) throws Exception {
        String base = baseUrl.trim();
        while (base.endsWith("/")) {
            base = base.substring(0, base.length() - 1);
        }
        String url = base.endsWith("/chat/completions")
                ? base
                : base + "/chat/completions";

        String payload = "{"
                + "\"model\":\"" + jsonEscape(model.isEmpty() ? "gpt-4o-mini" : model) + "\","
                + "\"temperature\":0.2,"
                + "\"messages\":["
                + "{\"role\":\"system\",\"content\":\"你是一名专业翻译。请把用户发来的文字准确、通顺地翻译成"
                + jsonEscape(targetLabel) + "，只输出译文本身，不要解释、不要加引号或标题。\"},"
                + "{\"role\":\"user\",\"content\":" + jsonEscape(text) + "}"
                + "]}";

        Map<String, String> headers = new HashMap<>();
        headers.put("Content-Type", "application/json");
        headers.put("Authorization", "Bearer " + apiKey);

        HttpResult res = request("POST", url, headers, payload, 60000);
        if (res.status != 200) {
            throw new IllegalStateException("接口返回 HTTP " + res.status + "："
                    + res.body.substring(0, Math.min(200, res.body.length())));
        }
        return res.body;
    }

    /** application/x-www-form-urlencoded 编码（空格用 +，与浏览器一致）。 */
    static String urlEncode(String s) throws Exception {
        return java.net.URLEncoder.encode(s, "UTF-8");
    }

    /** 简单 JSON 字符串转义。 */
    static String jsonEscape(String s) {
        StringBuilder sb = new StringBuilder();
        for (int i = 0; i < s.length(); i++) {
            char c = s.charAt(i);
            switch (c) {
                case '"': sb.append("\\\""); break;
                case '\\': sb.append("\\\\"); break;
                case '\n': sb.append("\\n"); break;
                case '\r': sb.append("\\r"); break;
                case '\t': sb.append("\\t"); break;
                default:
                    if (c < 0x20) {
                        sb.append(String.format("\\u%04x", (int) c));
                    } else {
                        sb.append(c);
                    }
            }
        }
        return sb.toString();
    }
}
