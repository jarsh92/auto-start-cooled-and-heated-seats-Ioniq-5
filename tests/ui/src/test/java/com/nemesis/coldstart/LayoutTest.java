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
 * Auto Seat 3.2.0 layout and behaviour on Android 4.4 (written with Claude).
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
        for (String label : new String[] {"Save", "Settings", "Close", "Test now", "All Off", "One level", "Steps"})
            assertNotNull(label, find(root, label));
        assertEquals(View.VISIBLE, a.heatOneBody.getVisibility()); assertEquals(View.GONE, a.heatStepsBody.getVisibility());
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
        a.allOffBtn.performClick(); assertTrue(a.sent.get(6).endsWith(" off"));
        find(root, "Save").performClick();
        // 3.2.0: one-level values, then the step settings (One level on both sides, starting steps).
        assertTrue(a.sent.get(7), a.sent.get(7).endsWith(" save 1 62 0 1 0 0 1 67 3 2 0 0 50 38 25 1 2 3 0 1 2 0 1 1 0 75 85 95 1 2 3 0 0 1 1"));

        // Settings behind the gear: main page hides, settings fit too, Done brings it back.
        find(root, "Settings").performClick();
        layout(root, w, h);
        assertEquals(View.VISIBLE, a.settingsPage.getVisibility());
        assertEquals(View.GONE, a.mainPage.getVisibility());
        fits(root, a, w, h, "Settings");
        a.enBtn.performClick(); assertFalse(a.enabled);
        assertEquals("Buckled", a.passBtn.getText().toString());
        a.passBtn.performClick(); assertFalse(a.passBuckled); assertEquals("Always", a.passBtn.getText().toString());
        find(root, "Done").performClick();
        layout(root, w, h);
        assertEquals(View.VISIBLE, a.mainPage.getVisibility());
        assertNotNull(find(root, "Settings"));
        a.finish();
    }

    // 3.2.0 temperature steps on both sides, last start 31 °F (Cold heating step).
    private void checkSteps(int w, int h) {
        UiHarness a = Robolectric.buildActivity(UiHarness.class).get();
        a.thresholdF = 59; a.coolEnabled = true; a.coolAboveF = 67;
        a.heatSteps = true; a.ventSteps = true; a.lastTempF = 31;
        a.buildScreen();
        View root = ((ViewGroup) a.findViewById(android.R.id.content)).getChildAt(0);
        layout(root, w, h);
        fits(root, a, w, h, "Steps");
        assertEquals(View.GONE, a.heatOneBody.getVisibility()); assertEquals(View.VISIBLE, a.heatStepsBody.getVisibility());
        assertEquals(View.VISIBLE, a.ventStepsBody.getVisibility());
        assertTrue(a.heatStepsBtn.isSelected()); assertFalse(a.heatOneBtn.isSelected());
        assertEquals("COLD · NOW", a.heatHeadName[1].getText().toString());
        assertEquals("COOL", a.heatHeadName[0].getText().toString());
        assertEquals("38°F", a.heatHeadTemp[1].getText().toString());
        assertEquals("Last start 31 °F → Cold heating step", a.statusLabel.getText().toString());
        // Tapping a cell steps the level; nothing is sent.
        assertEquals("Low", a.heatDrvCells[0].getText().toString());
        a.heatDrvCells[0].performClick(); assertEquals(2, a.heatDrv[0]); assertEquals("Med", a.heatDrvCells[0].getText().toString());
        a.heatDrvCells[2].performClick(); assertEquals(0, a.heatDrv[2]); assertEquals("Off", a.heatDrvCells[2].getText().toString());
        a.heatWhlCells[0].performClick(); assertEquals(1, a.heatWhl[0]); assertEquals("On", a.heatWhlCells[0].getText().toString());
        a.heatWhlCells[0].performClick(); assertEquals(0, a.heatWhl[0]);
        assertTrue(a.sent.isEmpty()); assertEquals("Unsaved changes", a.saveState.getText().toString());
        // Test now sends the step the last start used (Cold), or the hottest vent step.
        a.heatTestBtn.performClick(); assertTrue(a.sent.get(0), a.sent.get(0).endsWith(" heat 1 2 1"));
        assertTrue(a.sent.get(0).startsWith("Heating test (Cold step)|"));
        a.ventTestBtn.performClick(); assertTrue(a.sent.get(1), a.sent.get(1).endsWith(" vent 3 1"));
        // - and + move a step's temperature, but never past its neighbour.
        a.heatMinus[0].performClick(); assertEquals(49, a.heatT[0]); assertEquals("49°F", a.heatHeadTemp[0].getText().toString());
        for (int i = 0; i < 20; i++) a.heatPlus[2].performClick();
        assertEquals(37, a.heatT[2]);
        for (int i = 0; i < 20; i++) a.ventMinus[1].performClick();
        assertEquals(76, a.ventT[1]);
        assertEquals(2, a.sent.size());
        // Save sends both modes and every step.
        find(root, "Save").performClick();
        assertTrue(a.sent.get(2), a.sent.get(2).endsWith(" save 1 59 1 0 0 0 1 67 0 0 0 1 49 38 37 2 2 0 0 1 2 0 1 1 1 75 76 95 1 2 3 0 0 1 1"));
        // Ventilation starting at or below heating is refused before anything is sent.
        a.ventT[0] = 45; find(root, "Save").performClick(); assertEquals(3, a.sent.size());
        a.ventT[0] = 75;
        // A hot start marks the ventilation step instead.
        a.lastTempF = 88; a.refresh();
        assertEquals("HOT · NOW", a.ventHeadName[1].getText().toString());
        assertEquals("COLD", a.heatHeadName[1].getText().toString());
        // Back to One level: the 3.1.3 controls return, step values are kept.
        a.heatOneBtn.performClick();
        layout(root, w, h);
        assertEquals(View.VISIBLE, a.heatOneBody.getVisibility()); assertFalse(a.heatSteps); assertEquals(49, a.heatT[0]);
        fits(root, a, w, h, "Mixed");
        a.finish();
    }

    // Settings read from a 3.1.3 install (no step values yet) and a damaged one.
    @Test public void readsOldAndDamagedSettings() {
        UiHarness a = Robolectric.buildActivity(UiHarness.class).get();
        java.util.Map<String, String> v = new java.util.HashMap<String, String>();
        v.put("threshold_f", "59"); v.put("seat_drv", "3"); v.put("heat_mode", ""); v.put("last_temp_f", "");
        a.applyValues(v);
        assertEquals(59, a.thresholdF); assertFalse(a.heatSteps);
        assertArrayEquals(new int[] {50, 38, 25}, a.heatT); assertArrayEquals(new int[] {1, 2, 3}, a.heatDrv);
        assertEquals(MainActivity.NO_TEMP, a.lastTempF);
        v.put("heat_mode", "1"); v.put("heat_t1", "30"); v.put("heat_t2", "40"); v.put("heat_t3", "20"); v.put("last_temp_f", "47");
        a.applyValues(v);
        assertTrue(a.heatSteps); assertArrayEquals("out-of-order steps fall back", new int[] {50, 38, 25}, a.heatT);
        assertEquals(47, a.lastTempF);
        a.finish();
    }
    @Test public void stepsFitCarWindowMeasured() { checkSteps(1280, 407); }
    @Test public void stepsFitCarWindowWithMargin() { checkSteps(1280, 390); }
    @Test public void stepsFitStandardDensity() { checkSteps(1920, 720); }
    @Test public void stepsFitHighDensity() { checkSteps(1280, 480); }

    @Test public void fitsHeadUnitStandardDensity() { check(1920, 720); }
    @Test public void fitsWithStatusBar() { check(1920, 640); }
    @Test public void fitsIfHeadUnitIsHighDensity() { check(1280, 480); }
    @Test public void fitsNarrowerWindow() { check(1280, 620); }
    // 3.1.1: the car's real window, measured from Josh's photo: 1280 dp wide,
    // about 407 dp tall once the car's own top bar is taken out. Test a bit smaller too.
    @Test public void fitsCarWindowMeasured() { check(1280, 407); }
    @Test public void fitsCarWindowWithMargin() { check(1280, 390); }
}
