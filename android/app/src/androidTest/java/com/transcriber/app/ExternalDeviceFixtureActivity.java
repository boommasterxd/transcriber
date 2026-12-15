package com.transcriber.app;

import android.app.Activity;
import android.content.ClipData;
import android.content.Intent;
import android.graphics.Insets;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.text.InputType;
import android.view.WindowInsets;
import android.widget.Button;
import android.widget.EditText;
import android.widget.LinearLayout;
import java.util.ArrayList;

/** Runs as the separate test APK, using only its own Android framework libraries. */
public final class ExternalDeviceFixtureActivity extends Activity {
    static final String EDITOR_PREFIX = "Fixture prefix:";
    static final String PROTECTED_EDITOR_HINT = "Protected fixture editor";

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        LinearLayout controls = new LinearLayout(this);
        controls.setOrientation(LinearLayout.VERTICAL);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            controls.setOnApplyWindowInsetsListener((view, insets) -> {
                Insets bars = insets.getInsets(WindowInsets.Type.systemBars());
                view.setPadding(bars.left, bars.top, bars.right, bars.bottom);
                return insets;
            });
        }
        String target = getIntent().getStringExtra("target");
        if (target == null) {
            EditText ordinary = editor("Ordinary fixture editor", InputType.TYPE_TEXT_VARIATION_NORMAL);
            ordinary.setText(EDITOR_PREFIX);
            ordinary.setSelection(ordinary.length());
            controls.addView(ordinary);
            controls.addView(editor(PROTECTED_EDITOR_HINT, InputType.TYPE_TEXT_VARIATION_PASSWORD));
        } else {
            controls.addView(action("Send fixture audio", () -> share(target, Intent.ACTION_SEND)));
            controls.addView(action("Open fixture audio", () -> share(target, Intent.ACTION_VIEW)));
            controls.addView(action("Send two fixture files", () -> share(target, Intent.ACTION_SEND_MULTIPLE)));
        }
        setContentView(controls);
    }

    private Button action(String label, Runnable perform) {
        Button button = new Button(this);
        button.setAllCaps(false);
        button.setText(label);
        button.setOnClickListener(view -> perform.run());
        return button;
    }

    private EditText editor(String label, int variation) {
        EditText editor = new EditText(this);
        editor.setHint(label);
        editor.setInputType(InputType.TYPE_CLASS_TEXT | variation);
        return editor;
    }

    private void share(String target, String action) {
        Uri audio = FixtureAudioProvider.uri(getPackageName(), action);
        Intent intent = new Intent(action).setPackage(target);
        ClipData clips = ClipData.newRawUri("Fixture audio", audio);
        if (Intent.ACTION_SEND_MULTIPLE.equals(action)) {
            Uri second = FixtureAudioProvider.secondUri(getPackageName());
            ArrayList<Uri> streams = new ArrayList<>();
            streams.add(audio);
            streams.add(second);
            clips.addItem(new ClipData.Item(second));
            intent.setType(FixtureAudioProvider.MIME_TYPE);
            intent.putParcelableArrayListExtra(Intent.EXTRA_STREAM, streams);
        } else if (Intent.ACTION_SEND.equals(action)) {
            intent.setType(FixtureAudioProvider.MIME_TYPE);
            intent.putExtra(Intent.EXTRA_STREAM, audio);
        } else {
            intent.setDataAndType(audio, FixtureAudioProvider.MIME_TYPE);
        }
        intent.setClipData(clips);
        intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
        startActivity(intent);
    }
}
