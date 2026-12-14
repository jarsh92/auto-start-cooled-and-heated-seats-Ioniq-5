package com.nemesis.coldstart;

import android.graphics.Rect;
import android.view.View;
import android.view.ViewGroup;
import android.widget.Button;
import java.util.ArrayList;
import java.util.List;
import org.junit.Test;
import org.junit.runner.RunWith;
import org.robolectric.Robolectric;
import org.robolectric.RobolectricTestRunner;
import org.robolectric.annotation.Config;
import static org.junit.Assert.*;

/**
 * Auto Seat 3.1.2 layout and behaviour on Android 4.4 (written with Claude).
 * Every control must sit inside the window with no scrolling needed, at the
 * head unit's possible sizes. Picking a level is never a command; Apply,
 * Test, All Off and Save send exactly what 2.0 sent.
 */
@RunWith(RobolectricTestRunner.class)
@Config(sdk = 19, manifest = Config.NONE, qualifiers = "w1280dp-h720dp-mdpi")
public class LayoutTest {
    public static class UiHarness extends MainActivity {
        final List<String> sent = new ArrayList<String>();
        @Override void executeSeatAction(String name, String commands) { sent.add(name + "|" + commands); }
    }

    static boolean visible(View v) {
        for (View c = v; c != null; c = c.getParent() instanceof View ? (View) c.getParent() : null)
            if (c.getVisibility() != View.VISIBLE) return false;
        return true;
    }
    static Button find(View v, String text) {
        if (v instanceof Button && ((Button) v).getText().toString().equals(text) && visible(v)) return (Button) v;
        if (v instanceof ViewGroup) for (int i = 0; i < ((ViewGroup) v).getChildCount(); i++) {
            Button b = find(((ViewGroup) v).getChildAt(i), text); if (b != null) return b;
        }
        return null;
    }
    static void allButtons(View v, List<Button> out) {
        if (v instanceof Button && visible(v)) out.add((Button) v);
        if (v instanceof ViewGroup) for (int i = 0; i < ((ViewGroup) v).getChildCount(); i++) allButtons(((ViewGroup) v).getChildAt(i), out);
    }
    static void layout(View root, int w, int h) {
        root.measure(View.MeasureSpec.makeMeasureSpec(w, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(h, View.MeasureSpec.EXACTLY));
        root.layout(0, 0, w, h);
    }
    static Rect where(View root, View b) {
        Rect r = new Rect(); b.getDrawingRect(r); ((ViewGroup) root).offsetDescendantRectToMyCoords(b, r); return r;
    }
    static void fits(View root, UiHarness a, int w, int h, String page) {
        List<Button> buttons = new ArrayList<Button>();
        allButtons(root, buttons);
        assertTrue(page + ": buttons found", buttons.size() > 5);
        for (Button b : buttons) {
            Rect r = where(root, b);
            assertTrue(page + " " + b.getText() + " has size " + r.toShortString(), r.width() > 0 && r.height() > 0);
            assertTrue(page + " " + b.getText() + " outside " + w + "x" + h + ": " + r.toShortString(),
                    r.left >= 0 && r.top >= 0 && r.right <= w && r.bottom <= h);
            assertTrue(page + " " + b.getText() + " touch target " + r.height(), r.height() >= 44);
        }
        // 3.1.1: every slider must hold its whole thumb (the car showed it cut in half).
        for (android.widget.SeekBar sb : new android.widget.SeekBar[] {a.heatSlider(), a.ventSlider()}) {
            if (!visible(sb)) continue;
            int room = sb.getHeight() - sb.getPaddingTop() - sb.getPaddingBottom();
            int thumb = sb.getThumb().getIntrinsicHeight();
            assertTrue(page + " slider thumb " + thumb + " cut by room " + room, thumb <= room);
            Rect r = where(root, sb);
            assertTrue(page + " slider outside window " + r.toShortString(), r.top >= 0 && r.bottom <= h);
            // 3.1.2: the handle's middle must be on the line's middle (car showed it above).
            int lineMid = sb.getPaddingTop() + sb.getProgressDrawable().getBounds().centerY();
            int knobMid = sb.getPaddingTop() + sb.getThumb().getBounds().centerY();
            assertTrue(page + " slider handle middle " + knobMid + " vs line middle " + lineMid, Math.abs(knobMid - lineMid) <= 1);
            assertTrue(page + " own slider line in use", sb.getProgressDrawable() instanceof android.graphics.drawable.LayerDrawable
                    && ((android.graphics.drawable.LayerDrawable) sb.getProgressDrawable()).getDrawable(0) instanceof MainActivity.Line);
            System.out.println(page + " slider thumb " + thumb + " in " + room + ", handle mid " + knobMid + " line mid " + lineMid);
        }
        View content = a.bodyScroll.getChildAt(0);
        assertTrue(page + " needs scrolling at " + w + "x" + h + ": content " + content.getMeasuredHeight()
                + " > " + a.bodyScroll.getMeasuredHeight(), content.getMeasuredHeight() <= a.bodyScroll.getMeasuredHeight());
        System.out.println(page + " " + w + "x" + h + ": content " + content.getMeasuredHeight()
                + " of " + a.bodyScroll.getMeasuredHeight() + " dp available, " + buttons.size() + " buttons inside");
    }

    private void check(int w, int h) {
        UiHarness a = Robolectric.buildActivity(UiHarness.class).get();
        a.thresholdF = 62; a.wheel = true; a.seatDrv = 3; a.seatPass = 0;
        a.coolEnabled = true; a.coolAboveF = 67; a.ventDrv = 3; a.ventPass = 0;
        a.buildScreen();
        View root = ((ViewGroup) a.findViewById(android.R.id.content)).getChildAt(0);
        layout(root, w, h);
        fits(root, a, w, h, "Main");
        for (String label : new String[] {"Save", "Settings", "Close", "Test heating now", "Test ventilation now",
                "All Off · Both seats + steering wheel"}) assertNotNull(label, find(root, label));
        assertEquals("All changes saved", a.saveState.getText().toString());

        // Picking a level changes the setting only; nothing is sent.
        a.drvHeatSeg[1].performClick();
        assertEquals(1, a.seatDrv); assertTrue(a.sent.isEmpty());
        assertEquals("Unsaved changes", a.saveState.getText().toString());
        assertTrue(a.drvHeatSeg[1].isSelected()); assertFalse(a.drvHeatSeg[3].isSelected());
        // Apply sends one seat only, same helper commands as 2.0.
        a.applyDrvHeat.performClick(); assertTrue(a.sent.get(0).endsWith(" driver_heat 1"));
        a.applyPassHeat.performClick(); assertTrue(a.sent.get(1).endsWith(" passenger_heat 0"));
        a.applyDrvVent.performClick(); assertTrue(a.sent.get(2).endsWith(" driver 3"));
        a.passVentSeg[2].performClick(); a.applyPassVent.performClick(); assertTrue(a.sent.get(3).endsWith(" passenger 2"));
        a.wheelSeg[0].performClick(); assertFalse(a.wheel);
        a.heatTestBtn.performClick(); assertTrue(a.sent.get(4).endsWith(" heat 0 1 0"));
        a.ventTestBtn.performClick(); assertTrue(a.sent.get(5).endsWith(" vent 3 2"));
        find(root, "All Off · Both seats + steering wheel").performClick(); assertTrue(a.sent.get(6).endsWith(" off"));
        find(root, "Save").performClick();
        assertTrue(a.sent.get(7), a.sent.get(7).endsWith(" save 1 62 0 1 0 0 1 67 3 2 0"));

        // Settings behind the gear: main page hides, settings fit too, Done brings it back.
        find(root, "Settings").performClick();
        layout(root, w, h);
        assertEquals(View.VISIBLE, a.settingsPage.getVisibility());
        assertEquals(View.GONE, a.mainPage.getVisibility());
        fits(root, a, w, h, "Settings");
        a.enBtn.performClick(); assertFalse(a.enabled);
        find(root, "Done").performClick();
        layout(root, w, h);
        assertEquals(View.VISIBLE, a.mainPage.getVisibility());
        assertNotNull(find(root, "Settings"));
        a.finish();
    }

    @Test public void fitsHeadUnitStandardDensity() { check(1920, 720); }
    @Test public void fitsWithStatusBar() { check(1920, 640); }
    @Test public void fitsIfHeadUnitIsHighDensity() { check(1280, 480); }
    @Test public void fitsNarrowerWindow() { check(1280, 620); }
    // 3.1.1: the car's real window, measured from Josh's photo: 1280 dp wide,
    // about 407 dp tall once the car's own top bar is taken out. Test a bit smaller too.
    @Test public void fitsCarWindowMeasured() { check(1280, 407); }
    @Test public void fitsCarWindowWithMargin() { check(1280, 390); }
}
