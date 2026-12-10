package com.depotakip.app;

import android.app.Activity;
import android.content.Intent;
import android.net.Uri;
import androidx.annotation.NonNull;
import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;
import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.io.OutputStream;

public class MainActivity extends FlutterActivity {
    private static final int PICK_BACKUP = 310;
    private static final int SAVE_FILE = 311;
    private static final int MAX_BYTES = 16 * 1024 * 1024;
    private MethodChannel.Result pending;
    private byte[] pendingExport;

    @Override
    public void configureFlutterEngine(@NonNull FlutterEngine engine) {
        super.configureFlutterEngine(engine);
        new MethodChannel(engine.getDartExecutor().getBinaryMessenger(),
                "com.depotakip.app/appearance").setMethodCallHandler((call, result) -> {
            final android.content.SharedPreferences preferences =
                    getSharedPreferences("appearance", MODE_PRIVATE);
            if (call.method.equals("isLight")) {
                result.success(preferences.getBoolean("light", false));
            } else if (call.method.equals("setLight") && call.arguments instanceof Boolean) {
                preferences.edit().putBoolean("light", (Boolean) call.arguments).apply();
                result.success(null);
            } else {
                result.notImplemented();
            }
        });
        new MethodChannel(engine.getDartExecutor().getBinaryMessenger(),
                "com.depotakip.app/documents").setMethodCallHandler((call, result) -> {
            if (!call.method.equals("open") && !call.method.equals("save")) {
                result.notImplemented();
                return;
            }
            if (pending != null) {
                result.error("busy", "Another file operation is in progress.", null);
                return;
            }
            boolean saving = call.method.equals("save");
            Intent intent = new Intent(saving ? Intent.ACTION_CREATE_DOCUMENT : Intent.ACTION_OPEN_DOCUMENT);
            intent.addCategory(Intent.CATEGORY_OPENABLE);
            if (saving) {
                byte[] bytes = call.argument("bytes");
                String name = call.argument("name");
                String mime = call.argument("mime");
                if (bytes == null || bytes.length > MAX_BYTES || name == null || mime == null) {
                    result.error("invalid", "Invalid file export.", null);
                    return;
                }
                pendingExport = bytes;
                intent.setType(mime);
                intent.putExtra(Intent.EXTRA_TITLE, name);
            } else {
                intent.setType("*/*");
            }
            pending = result;
            try {
                startActivityForResult(intent, saving ? SAVE_FILE : PICK_BACKUP);
            } catch (RuntimeException exception) {
                finishFile(null, "picker");
            }
        });
    }

    @Override
    protected void onActivityResult(int request, int result, Intent data) {
        super.onActivityResult(request, result, data);
        if ((request != PICK_BACKUP && request != SAVE_FILE) || pending == null) return;
        Uri uri = data == null ? null : data.getData();
        if (result != Activity.RESULT_OK || uri == null) {
            finishFile(null, null);
            return;
        }
        byte[] bytes = pendingExport;
        new Thread(() -> {
            try {
                if (request == SAVE_FILE) {
                    try (OutputStream stream = getContentResolver().openOutputStream(uri, "wt")) {
                        if (stream == null) throw new java.io.IOException();
                        stream.write(bytes);
                        stream.flush();
                    }
                    runOnUiThread(() -> finishFile(true, null));
                } else {
                    byte[] input = readBounded(uri);
                    runOnUiThread(() -> finishFile(input, null));
                }
            } catch (Exception exception) {
                runOnUiThread(() -> finishFile(null, "io"));
            }
        }, "depo-documents").start();
    }

    private byte[] readBounded(Uri uri) throws java.io.IOException {
        try (InputStream input = getContentResolver().openInputStream(uri);
             ByteArrayOutputStream output = new ByteArrayOutputStream()) {
            if (input == null) throw new java.io.IOException();
            byte[] buffer = new byte[16384];
            int count;
            while ((count = input.read(buffer)) != -1) {
                if (output.size() + count > MAX_BYTES) throw new java.io.IOException();
                output.write(buffer, 0, count);
            }
            return output.toByteArray();
        }
    }

    private void finishFile(Object value, String error) {
        MethodChannel.Result callback = pending;
        pending = null;
        pendingExport = null;
        if (callback == null) return;
        if (error == null) callback.success(value);
        else callback.error(error, "File operation failed.", null);
    }
}
