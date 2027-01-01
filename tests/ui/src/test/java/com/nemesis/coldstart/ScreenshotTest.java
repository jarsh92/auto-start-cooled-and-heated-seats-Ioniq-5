package com.nemesis.coldstart;

import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.view.View;
import android.view.ViewGroup;
import java.io.FileOutputStream;
import org.junit.Test;
import org.junit.runner.RunWith;
import org.robolectric.Robolectric;
import org.robolectric.RobolectricTestRunner;
import org.robolectric.annotation.Config;
import org.robolectric.annotation.GraphicsMode;

/** Draws the real Auto Seat screen to PNG for review (written with Claude). Newer Android
 *  is used only because Android 4.4 cannot draw off-screen here; the layout code is the same. */
@RunWith(RobolectricTestRunner.class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = 33, manifest = Config.NONE, qualifiers = "w1280dp-h407dp-hdpi")
public class ScreenshotTest {
    void shot(boolean settings, String file) throws Exception { shot(settings, false, file); }
    void shot(boolean settings, boolean steps, String file) throws Exception { shot(settings, steps, 2, file); }
    void shot(boolean settings, boolean steps, int unit, String file) throws Exception {
        LayoutTest.UiHarness a = Robolectric.buildActivity(LayoutTest.UiHarness.class).setup().get();
        a.thresholdF = 62; a.wheel = true; a.seatDrv = 3; a.seatPass = 0;
        a.coolEnabled = true; a.coolAboveF = 67; a.ventDrv = 3; a.ventPass = 0;
        Thread.sleep(1500);
        org.robolectric.shadows.ShadowLooper.idleMainLooper();
        a.loadError = "";
        a.carUnit = unit;
        if (steps) { a.heatSteps = true; a.ventSteps = true; a.lastTempF = 31; a.heatT[0] = 59; }
        a.buildScreen();
        if (settings) a.showSettings(true);
        View root = ((ViewGroup) a.findViewById(android.R.id.content)).getChildAt(0);
        root.measure(View.MeasureSpec.makeMeasureSpec(1920, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(610, View.MeasureSpec.EXACTLY));
        root.layout(0, 0, 1920, 610);
        Bitmap bmp = Bitmap.createBitmap(1920, 610, Bitmap.Config.ARGB_8888);
        root.draw(new Canvas(bmp));
        FileOutputStream out = new FileOutputStream(file);
        bmp.compress(Bitmap.CompressFormat.PNG, 100, out);
        out.close();
    }
    @Test public void drawMain() throws Exception { shot(false, "/home/claude/as340/screen-one-level.png"); }
    @Test public void drawSteps() throws Exception { shot(false, true, "/home/claude/as340/screen-steps.png"); }
    @Test public void drawSettings() throws Exception { shot(true, "/home/claude/as340/screen-settings.png"); }
    @Test public void drawStepsC() throws Exception { shot(false, true, 1, "/home/claude/as340/screen-steps-celsius.png"); }
    @Test public void drawMainC() throws Exception { shot(false, false, 1, "/home/claude/as340/screen-one-level-celsius.png"); }
    @Test public void drawSettingsC() throws Exception { shot(true, false, 1, "/home/claude/as340/screen-settings-celsius.png"); }
}
