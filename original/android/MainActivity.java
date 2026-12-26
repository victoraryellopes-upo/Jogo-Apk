package br.indie.gtateresina;

import android.app.Activity;
import android.os.Bundle;
import android.view.WindowManager;
import android.webkit.WebSettings;
import android.webkit.WebView;

/** Invólucro offline: roda o jogo (assets/index.html) em tela cheia. */
public class MainActivity extends Activity {
    private WebView web;

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        web = new WebView(this);
        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        try {
            WebSettings.class.getMethod("setMediaPlaybackRequiresUserGesture", boolean.class).invoke(s, false);
        } catch (Exception ignored) {
        }
        setContentView(web);
        web.loadUrl("file:///android_asset/index.html");
    }

    @Override
    public void onWindowFocusChanged(boolean focus) {
        super.onWindowFocusChanged(focus);
        // tela cheia imersiva (hide navigation | fullscreen | immersive sticky | layout estável)
        if (focus) web.setSystemUiVisibility(2 | 4 | 4096 | 256 | 512 | 1024);
    }

    @Override
    public void onBackPressed() {
        // botão voltar pausa o jogo
        web.loadUrl("javascript:window.dispatchEvent(new KeyboardEvent('keydown',{key:'Escape'}))");
    }

    @Override
    protected void onPause() {
        super.onPause();
        web.onPause();
        web.pauseTimers();
    }

    @Override
    protected void onResume() {
        super.onResume();
        web.onResume();
        web.resumeTimers();
    }
}
