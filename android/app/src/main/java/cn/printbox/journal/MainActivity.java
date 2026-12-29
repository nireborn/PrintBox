package cn.printbox.journal;

import android.app.Activity;
import android.content.Intent;
import android.net.Uri;
import android.graphics.BitmapFactory;
import java.io.*;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;
import io.flutter.plugin.common.MethodCall;

/** 只访问应用私有目录，以及用户通过系统选择器明确选择的文档。 */
public final class MainActivity extends FlutterActivity {
    private static final int OPEN = 7201, SAVE = 7202, PHOTO = 7203;
    private final ExecutorService writes = Executors.newSingleThreadExecutor();
    private MethodChannel.Result pending;
    private byte[] outgoing;

    @Override public void configureFlutterEngine(FlutterEngine engine) {
        super.configureFlutterEngine(engine);
        new MethodChannel(engine.getDartExecutor().getBinaryMessenger(),
                "cn.printbox.journal/files").setMethodCallHandler(this::handle);
    }

    private void handle(MethodCall call, MethodChannel.Result reply) {
        if ("root".equals(call.method)) {
            reply.success(getFilesDir().getAbsolutePath());
            return;
        }
        if (pending != null) {
            reply.error("busy", "请先完成文件操作", null);
            return;
        }
        boolean save = "save".equals(call.method);
        boolean photo = "photo".equals(call.method);
        if (!save && !photo && !"open".equals(call.method)) {
            reply.notImplemented();
            return;
        }
        Intent intent = new Intent(save ? Intent.ACTION_CREATE_DOCUMENT : Intent.ACTION_OPEN_DOCUMENT);
        intent.addCategory(Intent.CATEGORY_OPENABLE);
        intent.setType(save ? "application/octet-stream" : photo ? "image/*" : "*/*");
        if (save) {
            String name = call.argument("name");
            intent.putExtra(Intent.EXTRA_TITLE, name);
            outgoing = call.argument("bytes");
        }
        pending = reply;
        try {
            startActivityForResult(intent, save ? SAVE : photo ? PHOTO : OPEN);
        } catch (RuntimeException e) {
            pending = null;
            outgoing = null;
            reply.error("chooser", "无法打开系统文件选择器", null);
        }
    }

    @Override protected void onActivityResult(int request, int result, Intent data) {
        if (pending == null || (request != OPEN && request != SAVE && request != PHOTO)) {
            super.onActivityResult(request, result, data);
            return;
        }
        final MethodChannel.Result reply = pending;
        final byte[] bytes = outgoing;
        pending = null;
        outgoing = null;
        Uri uri = data == null ? null : data.getData();
        if (result != Activity.RESULT_OK || uri == null) {
            reply.success(null);
            return;
        }
        writes.execute(() -> {
            try {
                if (request == SAVE) {
                    try (OutputStream out = getContentResolver().openOutputStream(uri, "wt")) {
                        if (out == null) throw new IOException();
                        out.write(bytes);
                        out.flush();
                    }
                    runOnUiThread(() -> reply.success(true));
                } else {
                    int limit = (request == PHOTO ? 12 : 128) * 1024 * 1024;
                    try (InputStream in = getContentResolver().openInputStream(uri);
                         ByteArrayOutputStream buffer = new ByteArrayOutputStream()) {
                        if (in == null) throw new IOException();
                        byte[] block = new byte[32768];
                        int n;
                        while ((n = in.read(block)) != -1) {
                            if (buffer.size()+n > limit) throw new IOException("文件过大");
                            buffer.write(block, 0, n);
                        }
                        byte[] raw = buffer.toByteArray();
                        if (request == PHOTO) {
                            BitmapFactory.Options opts = new BitmapFactory.Options();
                            opts.inJustDecodeBounds = true;
                            BitmapFactory.decodeByteArray(raw, 0, raw.length, opts);
                            if (opts.outWidth <= 0 || opts.outHeight <= 0) throw new IOException("无法识别图片");
                        }
                        runOnUiThread(() -> reply.success(raw));
                    }
                }
            } catch (IOException | RuntimeException e) {
                runOnUiThread(() -> reply.error("file", "文件读写失败，请检查格式、空间与大小。照片上限 12 MB，备份上限 128 MB。", null));
            }
        });
    }
    @Override protected void onDestroy() {
        writes.shutdown();
        super.onDestroy();
    }
}
