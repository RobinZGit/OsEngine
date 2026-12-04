package com.multilogictrade.trainer;

import android.app.Activity;
import android.content.Intent;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Environment;
import android.os.PowerManager;
import android.view.View;
import android.view.WindowManager;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceError;
import android.webkit.WebResourceRequest;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.Button;
import android.widget.TextView;
import android.widget.Toast;

import java.io.File;
import java.util.ArrayList;
import java.util.List;

/**
 * Оболочка тренера: WebView + foreground-сервис + wake lock.
 *
 * Приложение открывает экспортированный из веб-тренажёра HTML, не даёт экрану
 * и процессу заснуть и автоматически поднимает foreground-сервис, чтобы Android
 * не выгрузил сессию во время тренировки.
 */
public class MainActivity extends Activity {

    private static final int REQ_PICK_HTML = 4107;

    private WebView webView;
    private TextView statusView;
    private Button lockButton;
    private PowerManager.WakeLock wakeLock;
    private boolean keepAwake = true;
    private boolean loadFailed = false;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        setContentView(R.layout.activity_main);

        webView = findViewById(R.id.web_view);
        statusView = findViewById(R.id.status_view);
        lockButton = findViewById(R.id.btn_lock);
        Button openButton = findViewById(R.id.btn_open);

        WebSettings settings = webView.getSettings();
        settings.setJavaScriptEnabled(true);
        settings.setDomStorageEnabled(true);
        settings.setDatabaseEnabled(true);
        settings.setAllowFileAccess(true);
        settings.setAllowContentAccess(true);
        settings.setLoadWithOverviewMode(true);
        settings.setUseWideViewPort(true);
        settings.setBuiltInZoomControls(false);
        settings.setDisplayZoomControls(false);
        settings.setMediaPlaybackRequiresUserGesture(false);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
            settings.setMixedContentMode(WebSettings.MIXED_CONTENT_ALWAYS_ALLOW);
        }

        webView.setWebViewClient(new WebViewClient() {
            @Override
            public boolean shouldOverrideUrlLoading(WebView view, String url) {
                if (url == null) {
                    return false;
                }
                if (url.startsWith("http://") || url.startsWith("https://")
                        || url.startsWith("file://") || url.startsWith("content://")
                        || url.startsWith("data:") || url.startsWith("about:")) {
                    view.loadUrl(url);
                    return true;
                }
                try {
                    startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(url)));
                } catch (Exception ignored) {
                    // Внешнее приложение не найдено — молча игнорируем.
                }
                return true;
            }

            @Override
            public void onPageFinished(WebView view, String url) {
                if (!loadFailed && url != null && statusView != null) {
                    statusView.setText("Загружен: " + displayName(Uri.parse(url)));
                }
            }

            @Override
            public void onReceivedError(WebView view, WebResourceRequest request, WebResourceError error) {
                if (request != null && request.isForMainFrame()) {
                    loadFailed = true;
                    if (statusView != null) {
                        statusView.setText("Ошибка загрузки HTML: " + error.getDescription());
                    }
                }
            }
        });
        webView.setWebChromeClient(new WebChromeClient() {
            @Override
            public void onReceivedTitle(WebView view, String title) {
                if (title != null && !title.isEmpty() && statusView != null) {
                    statusView.setText(title);
                }
            }
        });

        openButton.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                pickHtmlFile();
            }
        });
        lockButton.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                setKeepAwake(!keepAwake);
            }
        });

        setKeepAwake(true);
        handleIntent(getIntent());
    }

    @Override
    protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        setIntent(intent);
        handleIntent(intent);
    }

    private void handleIntent(Intent intent) {
        Uri data = intent == null ? null : intent.getData();
        if (data != null) {
            loadUri(data);
            return;
        }
        File latest = findLatestDownloadedTrainer();
        if (latest != null) {
            loadUri(Uri.fromFile(latest));
        } else {
            webView.loadDataWithBaseURL(null,
                    "<html><body style='font-family:sans-serif;padding:24px;background:#0f172a;color:#e5e7eb'>"
                            + "<h2>MultiLogic Trainer</h2>"
                            + "<p>Откройте экспортированный HTML-файл тренера кнопкой ниже или через проводник: "
                            + "«Открыть с помощью» → «MultiLogic Trainer».</p>"
                            + "<p style='color:#94a3b8'>APK удерживает экран включённым и работает "
                            + "в foreground-сервисе с wake lock, поэтому тренировка не прерывается "
                            + "при блокировке экрана.</p>"
                            + "</body></html>",
                    "text/html", "UTF-8", null);
            statusView.setText("HTML не выбран — нажмите «Открыть HTML»");
        }
    }

    private void loadUri(Uri uri) {
        try {
            loadFailed = false;
            webView.loadUrl(uri.toString());
            statusView.setText("Загружен: " + displayName(uri));
        } catch (Exception e) {
            Toast.makeText(this, "Не удалось открыть HTML: " + e.getMessage(), Toast.LENGTH_LONG).show();
        }
    }

    private String displayName(Uri uri) {
        String last = uri.getLastPathSegment();
        return last == null || last.isEmpty() ? uri.toString() : last;
    }

    private void pickHtmlFile() {
        Intent intent = new Intent(Intent.ACTION_OPEN_DOCUMENT);
        intent.addCategory(Intent.CATEGORY_OPENABLE);
        intent.setType("text/html");
        intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
        try {
            startActivityForResult(intent, REQ_PICK_HTML);
        } catch (Exception e) {
            Intent fallback = new Intent(Intent.ACTION_GET_CONTENT);
            fallback.addCategory(Intent.CATEGORY_OPENABLE);
            fallback.setType("*/*");
            startActivityForResult(fallback, REQ_PICK_HTML);
        }
    }

    @Override
    protected void onActivityResult(int requestCode, int resultCode, Intent data) {
        super.onActivityResult(requestCode, resultCode, data);
        if (requestCode == REQ_PICK_HTML && resultCode == RESULT_OK && data != null && data.getData() != null) {
            loadUri(data.getData());
        }
    }

    private File findLatestDownloadedTrainer() {
        try {
            File downloads = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS);
            File[] files = downloads == null ? null : downloads.listFiles();
            if (files == null) {
                return null;
            }
            List<File> candidates = new ArrayList<>();
            for (File f : files) {
                String name = f.getName().toLowerCase();
                if (f.isFile() && name.endsWith(".html") && name.contains("trainer")) {
                    candidates.add(f);
                }
            }
            if (candidates.isEmpty()) {
                return null;
            }
            File newest = candidates.get(0);
            for (File f : candidates) {
                if (f.lastModified() > newest.lastModified()) {
                    newest = f;
                }
            }
            return newest;
        } catch (Exception e) {
            return null;
        }
    }

    private void setKeepAwake(boolean enabled) {
        keepAwake = enabled;
        if (enabled) {
            if (wakeLock == null) {
                PowerManager pm = (PowerManager) getSystemService(POWER_SERVICE);
                wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "MultiLogicTrainer:TrainerWakeLock");
                wakeLock.setReferenceCounted(false);
            }
            if (!wakeLock.isHeld()) {
                wakeLock.acquire();
            }
            getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
            startKeepAliveService();
            lockButton.setText(R.string.sleep_blocked);
            statusView.setText("Wake lock включён · foreground-сервис активен");
        } else {
            getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
            if (wakeLock != null && wakeLock.isHeld()) {
                wakeLock.release();
            }
            stopService(new Intent(this, TrainerKeepAliveService.class));
            lockButton.setText(R.string.sleep_allowed);
            statusView.setText("Wake lock выключен · сервис остановлен");
        }
    }

    private void startKeepAliveService() {
        Intent service = new Intent(this, TrainerKeepAliveService.class);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startForegroundService(service);
        } else {
            startService(service);
        }
    }

    @Override
    protected void onResume() {
        super.onResume();
        if (keepAwake) {
            setKeepAwake(true);
        }
    }

    @Override
    protected void onPause() {
        super.onPause();
        getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        if (wakeLock != null && wakeLock.isHeld()) {
            wakeLock.release();
        }
    }

    @Override
    public void onBackPressed() {
        if (webView != null && webView.canGoBack()) {
            webView.goBack();
        } else {
            super.onBackPressed();
        }
    }

    @Override
    protected void onDestroy() {
        if (isFinishing()) {
            stopService(new Intent(this, TrainerKeepAliveService.class));
        }
        if (wakeLock != null && wakeLock.isHeld()) {
            wakeLock.release();
        }
        wakeLock = null;
        if (webView != null) {
            webView.loadUrl("about:blank");
            webView.destroy();
            webView = null;
        }
        super.onDestroy();
    }
}
