package com.d51youkun.metamonfps;

import android.app.Activity;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.view.InputDevice;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.View;
import android.view.WindowManager;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;

import java.util.Locale;

/** MetamonFPS Android: WebView shell + gamepad (Joy-Con) bridge. */
public class MainActivity extends Activity {
    private WebView web;
    private final float[] axes = new float[4];
    private final int[] buttons = new int[16];
    private String padName = "";
    private final Handler handler = new Handler(Looper.getMainLooper());
    private final Runnable padPump = new Runnable() {
        @Override public void run() {
            pushPadState();
            handler.postDelayed(this, 33);
        }
    };

    @Override protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        web = new WebView(this);
        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setMediaPlaybackRequiresUserGesture(false);
        s.setLoadWithOverviewMode(true);
        s.setUseWideViewPort(true);
        web.setWebViewClient(new WebViewClient());
        web.setBackgroundColor(0xFF79C7F2);
        setContentView(web);
        hideSystemUi();
        web.loadUrl("file:///android_asset/index.html");
    }

    private void hideSystemUi() {
        getWindow().getDecorView().setSystemUiVisibility(
                View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                        | View.SYSTEM_UI_FLAG_FULLSCREEN
                        | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                        | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                        | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                        | View.SYSTEM_UI_FLAG_LAYOUT_STABLE);
    }

    @Override public void onWindowFocusChanged(boolean hasFocus) {
        super.onWindowFocusChanged(hasFocus);
        if (hasFocus) hideSystemUi();
    }

    @Override protected void onResume() {
        super.onResume();
        handler.post(padPump);
    }

    @Override protected void onPause() {
        handler.removeCallbacks(padPump);
        super.onPause();
    }

    @Override public void onBackPressed() {
        // Keep the game running; back does nothing in-game.
    }

    private static boolean isGamepad(InputDevice dev) {
        if (dev == null) return false;
        int sources = dev.getSources();
        return (sources & InputDevice.SOURCE_GAMEPAD) == InputDevice.SOURCE_GAMEPAD
                || (sources & InputDevice.SOURCE_JOYSTICK) == InputDevice.SOURCE_JOYSTICK;
    }

    @Override public boolean dispatchGenericMotionEvent(MotionEvent ev) {
        if ((ev.getSource() & InputDevice.SOURCE_JOYSTICK) == InputDevice.SOURCE_JOYSTICK
                && ev.getAction() == MotionEvent.ACTION_MOVE) {
            InputDevice dev = ev.getDevice();
            if (dev != null) padName = dev.getName();
            axes[0] = ev.getAxisValue(MotionEvent.AXIS_X);
            axes[1] = ev.getAxisValue(MotionEvent.AXIS_Y);
            axes[2] = ev.getAxisValue(MotionEvent.AXIS_Z);
            axes[3] = ev.getAxisValue(MotionEvent.AXIS_RZ);
            // Triggers as axes on some pads (Joy-Con ZR/ZL are digital, handled as keys)
            float lt = Math.max(ev.getAxisValue(MotionEvent.AXIS_LTRIGGER),
                    ev.getAxisValue(MotionEvent.AXIS_BRAKE));
            float rt = Math.max(ev.getAxisValue(MotionEvent.AXIS_RTRIGGER),
                    ev.getAxisValue(MotionEvent.AXIS_GAS));
            if (lt > 0.3f) buttons[6] = 1; else if (buttons[6] == 2) buttons[6] = 0;
            if (rt > 0.3f) buttons[7] = 1; else if (buttons[7] == 2) buttons[7] = 0;
            if (lt > 0.3f) buttons[6] = 2;
            if (rt > 0.3f) buttons[7] = 2;
            return true;
        }
        return super.dispatchGenericMotionEvent(ev);
    }

    private int buttonIndex(int keyCode) {
        switch (keyCode) {
            case KeyEvent.KEYCODE_BUTTON_B: return 0;   // B (bottom): jump
            case KeyEvent.KEYCODE_BUTTON_A: return 1;   // A (right): build toggle
            case KeyEvent.KEYCODE_BUTTON_X: return 2;   // pickup / reload
            case KeyEvent.KEYCODE_BUTTON_Y: return 3;   // weapon switch
            case KeyEvent.KEYCODE_BUTTON_L1: return 4;  // L: piece cycle
            case KeyEvent.KEYCODE_BUTTON_R1: return 5;  // R: place
            case KeyEvent.KEYCODE_BUTTON_L2: return 6;  // ZL: aim
            case KeyEvent.KEYCODE_BUTTON_R2: return 7;  // ZR: fire
            case KeyEvent.KEYCODE_DPAD_UP: return 12;   // heal
            case KeyEvent.KEYCODE_DPAD_DOWN: return 13; // view toggle
            default: return -1;
        }
    }

    @Override public boolean dispatchKeyEvent(KeyEvent ev) {
        if (isGamepad(ev.getDevice())) {
            int idx = buttonIndex(ev.getKeyCode());
            if (idx >= 0) {
                if (ev.getDevice() != null) padName = ev.getDevice().getName();
                buttons[idx] = ev.getAction() == KeyEvent.ACTION_DOWN ? 1 : 0;
                return true;
            }
        }
        return super.dispatchKeyEvent(ev);
    }

    private void pushPadState() {
        if (web == null) return;
        boolean anyPad = padName != null && !padName.isEmpty();
        if (!anyPad) {
            web.evaluateJavascript("window.__padState=null;", null);
            return;
        }
        StringBuilder b = new StringBuilder();
        for (int i = 0; i < buttons.length; i++) {
            if (i > 0) b.append(',');
            b.append(buttons[i] > 0 ? 1 : 0);
        }
        String js = String.format(Locale.US,
                "window.__padState={axes:[%f,%f,%f,%f],buttons:[%s],name:%s};",
                axes[0], axes[1], axes[2], axes[3], b.toString(),
                org.json.JSONObject.quote(padName));
        web.evaluateJavascript(js, null);
    }
}
