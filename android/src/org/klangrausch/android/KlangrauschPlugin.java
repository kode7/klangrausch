package org.klangrausch.android;

import android.annotation.SuppressLint;
import android.app.Activity;
import android.app.Presentation;
import android.content.Context;
import android.graphics.Bitmap;
import android.hardware.display.DisplayManager;
import android.hardware.display.VirtualDisplay;
import android.net.Uri;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.util.Base64;
import android.util.Log;
import android.view.InputDevice;
import android.view.KeyCharacterMap;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.Surface;
import android.view.WindowManager;
import android.webkit.ConsoleMessage;
import android.webkit.JavascriptInterface;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceRequest;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.UsedByGodot;
import org.json.JSONObject;

import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Shows a WebView on an OpenXR surface and reports live levels of its audio.
 * Only the current spectrum and waveform (192 bytes) leave the page; no audio is stored.
 */
public class KlangrauschPlugin extends GodotPlugin {
    private static final String TAG = "Klangrausch";
    private static final byte[] NONE = new byte[0];

    /** Taps media elements the page plays. Same 64 log bands as audio.gd. */
    private static final String HOOK = "(function(){if(window.__qd)return;window.__qd=1;"
            + "var ctx,an,F,W,out=new Uint8Array(192),last=null;"
            + "function hook(el){last=el;window.__qdEl=el;if(el.__qdOn){ctx.resume();return;}"
            + "var s=el.currentSrc||el.src||'';"
            // Cross-origin media without CORS would turn silent when tapped: leave it alone.
            + "if(s&&s.indexOf('blob:')!==0&&!el.crossOrigin){console.log('QD skip '+s.split('/')[2]);return;}"
            + "try{if(!ctx){ctx=new AudioContext();an=ctx.createAnalyser();an.fftSize=2048;"
            + "an.smoothingTimeConstant=0;an.minDecibels=-82;an.maxDecibels=-18;"
            + "F=new Uint8Array(1024);W=new Uint8Array(2048);an.connect(ctx.destination);setInterval(send,16);}"
            + "ctx.createMediaElementSource(el).connect(an);el.__qdOn=1;ctx.resume();console.log('QD tapped');"
            + "}catch(e){console.log('QD '+e);}}"
            + "function send(){if(!last||last.paused||ctx.state!=='running')return;"
            + "an.getByteFrequencyData(F);an.getByteTimeDomainData(W);var hz=ctx.sampleRate/2048;"
            + "for(var i=0;i<64;i++){var a=Math.floor(35*Math.pow(400,i/64)/hz),"
            + "b=Math.max(a+1,Math.ceil(35*Math.pow(400,(i+1)/64)/hz)),m=0;"
            + "for(var k=a;k<b&&k<1024;k++)if(F[k]>m)m=F[k];out[i]=m;}"
            + "for(i=0;i<128;i++)out[64+i]=W[i*8];"
            + "KlangrauschAudio.push(btoa(String.fromCharCode.apply(null,out)));}"
            + "var p=HTMLMediaElement.prototype.play;"
            + "HTMLMediaElement.prototype.play=function(){hook(this);return p.apply(this,arguments);};"
            + "document.querySelectorAll('audio,video').forEach(function(e){if(!e.paused)hook(e);});"
            + "})();";

    private final Handler main = new Handler(Looper.getMainLooper());
    private final KeyCharacterMap keys = KeyCharacterMap.load(KeyCharacterMap.VIRTUAL_KEYBOARD);
    private WebView web;
    private Presentation presentation;
    private VirtualDisplay display;
    private long downTime;
    private volatile byte[] frame = NONE;
    private volatile long frameTime;
    private volatile String title = "";

    public KlangrauschPlugin(Godot godot) {
        super(godot);
    }

    @Override
    public String getPluginName() {
        return "KlangrauschAndroid";
    }

    private final class AudioBridge {
        @JavascriptInterface
        public void push(String data) {
            if (data == null || data.length() != 256) return;
            try {
                frame = Base64.decode(data, Base64.DEFAULT);
                frameTime = SystemClock.uptimeMillis();
            } catch (IllegalArgumentException ignored) {
                // Not a frame; keep the previous one.
            }
        }
    }

    @SuppressLint({"SetJavaScriptEnabled", "AddJavascriptInterface"})
    @UsedByGodot
    public void start(Surface surface, int width, int height, String url) {
        main.post(() -> {
            Activity activity = getActivity();
            if (activity == null || web != null) return;
            DisplayManager dm = (DisplayManager) activity.getSystemService(Context.DISPLAY_SERVICE);
            display = dm.createVirtualDisplay("klangrausch-web", width, height, 160, surface,
                    DisplayManager.VIRTUAL_DISPLAY_FLAG_OWN_CONTENT_ONLY
                            | DisplayManager.VIRTUAL_DISPLAY_FLAG_PRESENTATION);
            presentation = new Presentation(activity, display.getDisplay());
            presentation.getWindow().addFlags(WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED);
            web = new WebView(presentation.getContext());
            WebSettings s = web.getSettings();
            s.setJavaScriptEnabled(true);
            s.setDomStorageEnabled(true);
            s.setMediaPlaybackRequiresUserGesture(false);
            s.setUseWideViewPort(true);
            s.setAllowFileAccess(false);
            s.setAllowContentAccess(false);
            // Ask for the desktop page: the mobile one mostly advertises the phone app.
            Matcher m = Pattern.compile("Chrome/[0-9.]+").matcher(s.getUserAgentString());
            s.setUserAgentString("Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) "
                    + (m.find() ? m.group() : "Chrome/140.0.0.0") + " Safari/537.36");
            web.addJavascriptInterface(new AudioBridge(), "KlangrauschAudio");
            web.setWebViewClient(new WebViewClient() {
                @Override
                public void onPageStarted(WebView v, String u, Bitmap icon) {
                    v.evaluateJavascript(HOOK, null);
                }

                @Override
                public void onPageFinished(WebView v, String u) {
                    v.evaluateJavascript(HOOK, null);
                }

                @Override
                public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) {
                    return !isWeb(r.getUrl().toString());
                }
            });
            web.setWebChromeClient(new WebChromeClient() {
                @Override
                public void onReceivedTitle(WebView v, String t) {
                    title = t == null ? "" : t;
                }

                @Override
                public boolean onConsoleMessage(ConsoleMessage c) {
                    if (c.message().startsWith("QD")) Log.i(TAG, c.message());
                    return true;
                }
            });
            presentation.setContentView(web);
            presentation.show();
            web.requestFocus();
            web.loadUrl(url);
            Log.i(TAG, "browser started");
        });
    }

    private static boolean isWeb(String url) {
        return "https".equals(Uri.parse(url).getScheme());
    }

    private void withWeb(Runnable r) {
        main.post(() -> {
            if (web != null) r.run();
        });
    }

    @UsedByGodot
    public void loadUrl(String url) {
        if (isWeb(url)) withWeb(() -> web.loadUrl(url));
    }

    @UsedByGodot
    public void goBack() {
        withWeb(() -> web.goBack());
    }

    @UsedByGodot
    public void reload() {
        withWeb(() -> web.reload());
    }

    @UsedByGodot
    public void togglePlay() {
        withWeb(() -> web.evaluateJavascript("(function(){var b=document.querySelector('.playControls__play');"
                + "if(b){b.click();return;}var e=window.__qdEl;if(e){e.paused?e.play():e.pause();}})()", null));
    }

    @UsedByGodot
    public void pauseMedia() {
        withWeb(() -> web.evaluateJavascript(
                "(function(){var e=window.__qdEl;if(e&&!e.paused){var b=document.querySelector('.playControls__play');"
                        + "b?b.click():e.pause();}})()", null));
    }

    @UsedByGodot
    public String getTitle() {
        return title;
    }

    @UsedByGodot
    public byte[] getAudioFrame() {
        return SystemClock.uptimeMillis() - frameTime < 400 ? frame : NONE;
    }

    /** action: 0 down, 1 up, 2 move, 3 cancel (same values as MotionEvent). */
    @UsedByGodot
    public void touch(int action, float x, float y) {
        withWeb(() -> {
            long now = SystemClock.uptimeMillis();
            if (action == MotionEvent.ACTION_DOWN) downTime = now;
            MotionEvent e = MotionEvent.obtain(downTime, now, action, x, y, 0);
            e.setSource(InputDevice.SOURCE_TOUCHSCREEN);
            web.dispatchTouchEvent(e);
            e.recycle();
        });
    }

    @UsedByGodot
    public void scroll(float x, float y, float amount) {
        withWeb(() -> {
            MotionEvent.PointerProperties p = new MotionEvent.PointerProperties();
            p.toolType = MotionEvent.TOOL_TYPE_MOUSE;
            MotionEvent.PointerCoords c = new MotionEvent.PointerCoords();
            c.x = x;
            c.y = y;
            c.setAxisValue(MotionEvent.AXIS_VSCROLL, amount * 0.25f);
            long now = SystemClock.uptimeMillis();
            MotionEvent e = MotionEvent.obtain(now, now, MotionEvent.ACTION_SCROLL, 1,
                    new MotionEvent.PointerProperties[]{p}, new MotionEvent.PointerCoords[]{c},
                    0, 0, 1, 1, 0, 0, InputDevice.SOURCE_MOUSE, 0);
            web.dispatchGenericMotionEvent(e);
            e.recycle();
        });
    }

    @UsedByGodot
    public void typeText(String text) {
        withWeb(() -> {
            if ("\b".equals(text)) {
                key(KeyEvent.KEYCODE_DEL);
                return;
            }
            if ("\n".equals(text)) {
                key(KeyEvent.KEYCODE_ENTER);
                return;
            }
            KeyEvent[] events = keys.getEvents(text.toCharArray());
            if (events != null) {
                for (KeyEvent e : events) web.dispatchKeyEvent(e);
            } else { // Umlauts have no key on the virtual keyboard.
                web.evaluateJavascript("document.execCommand('insertText',false,"
                        + JSONObject.quote(text) + ")", null);
            }
        });
    }

    private void key(int code) {
        web.dispatchKeyEvent(new KeyEvent(KeyEvent.ACTION_DOWN, code));
        web.dispatchKeyEvent(new KeyEvent(KeyEvent.ACTION_UP, code));
    }

    @Override
    public void onMainPause() {
        if (web != null) {
            pauseMedia();
        }
    }

    @Override
    public void onMainDestroy() {
        if (web == null) return;
        presentation.dismiss();
        web.destroy();
        display.release();
        web = null;
    }
}
