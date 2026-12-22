package com.transcriber.app;

import android.content.ContentProvider;
import android.content.ContentValues;
import android.content.Intent;
import android.database.Cursor;
import android.database.MatrixCursor;
import android.net.Uri;
import android.os.Binder;
import android.os.Bundle;
import android.os.ParcelFileDescriptor;
import android.provider.OpenableColumns;
import java.io.FileNotFoundException;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.util.Objects;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;

/** Separate-UID synthetic provider. Never reads or writes real user files. */
public final class BlockingAudioProvider extends ContentProvider {
    private volatile CountDownLatch entered = new CountDownLatch(1);
    private volatile CountDownLatch release = new CountDownLatch(1);

    @Override public boolean onCreate() { return true; }

    @Override public Bundle call(String method, String argument, Bundle extras) {
        switch (method) {
            case "grant" -> {
                long identity = Binder.clearCallingIdentity();
                try {
                    Uri uri = Uri.parse(Objects.requireNonNull(extras).getString("uri"));
                    Objects.requireNonNull(getContext()).grantUriPermission(
                        argument, uri, Intent.FLAG_GRANT_READ_URI_PERMISSION);
                } finally {
                    Binder.restoreCallingIdentity(identity);
                }
            }
            case "reset" -> {
                entered = new CountDownLatch(1);
                release = new CountDownLatch(1);
            }
            case "entered" -> await(entered, 10);
            case "release" -> release.countDown();
            default -> throw new IllegalArgumentException("Unknown fixture command");
        }
        return Bundle.EMPTY;
    }

    @Override public String getType(Uri uri) {
        stall(uri, "type");
        return "audio/wav";
    }

    @Override public Cursor query(Uri uri, String[] projection, String selection, String[] args, String sort) {
        stall(uri, "metadata");
        MatrixCursor cursor = new MatrixCursor(new String[] {OpenableColumns.DISPLAY_NAME});
        cursor.addRow(new Object[] {"fixture.wav"});
        return cursor;
    }

    @Override public ParcelFileDescriptor openFile(Uri uri, String mode) throws FileNotFoundException {
        stall(uri, "open");
        try {
            if (uri.getPath().contains("known")) {
                File audio = new File(Objects.requireNonNull(getContext()).getCacheDir(), "known.wav");
                try (FileOutputStream stream = new FileOutputStream(audio)) {
                    stream.write(new byte[] {1, 2, 3, 4});
                }
                return ParcelFileDescriptor.open(audio, ParcelFileDescriptor.MODE_READ_ONLY);
            }
            ParcelFileDescriptor[] pipe = ParcelFileDescriptor.createReliablePipe();
            new Thread(() -> write(uri, pipe[1]), "fixture-audio").start();
            return pipe[0];
        } catch (IOException cause) {
            throw new FileNotFoundException("Fixture pipe unavailable");
        }
    }

    private void write(Uri uri, ParcelFileDescriptor destination) {
        try {
            ParcelFileDescriptor.AutoCloseOutputStream output =
                new ParcelFileDescriptor.AutoCloseOutputStream(destination);
            output.write(new byte[] {1, 2, 3, 4});
            stall(uri, "read");
            if (uri.getPath().contains("error")) destination.closeWithError("Fixture failure");
            else output.close();
        } catch (IOException ignored) {
            // The import process can be killed while this fixture is writing.
        }
    }

    private void stall(Uri uri, String phase) {
        if (uri.getPath().contains(phase)) {
            entered.countDown();
            await(release, 90);
        }
    }

    private void await(CountDownLatch latch, int seconds) {
        try {
            if (!latch.await(seconds, TimeUnit.SECONDS)) throw new IllegalStateException("Fixture timed out");
        } catch (InterruptedException interrupted) {
            Thread.currentThread().interrupt();
            throw new IllegalStateException("Fixture interrupted");
        }
    }

    @Override public Uri insert(Uri uri, ContentValues values) { return null; }
    @Override public int delete(Uri uri, String selection, String[] args) { return 0; }
    @Override public int update(Uri uri, ContentValues values, String selection, String[] args) { return 0; }
}
