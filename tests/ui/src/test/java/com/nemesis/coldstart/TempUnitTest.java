package com.nemesis.coldstart;

import android.view.View;
import android.view.ViewGroup;
import java.util.HashMap;
import java.util.Map;
import org.junit.Test;
import org.junit.runner.RunWith;
import org.robolectric.Robolectric;
import org.robolectric.RobolectricTestRunner;
import org.robolectric.annotation.Config;
import static org.junit.Assert.*;

/** Auto Seat 3.4.0: the screen follows the car's temperature unit (written with Claude). */
@RunWith(RobolectricTestRunner.class)
@Config(sdk = 19, manifest = Config.NONE, qualifiers = "w1280dp-h720dp-mdpi")
public class TempUnitTest {
    static Map<String, String> saved(String unit) {
        Map<String, String> v = new HashMap<String, String>();
        v.put("threshold_f", "59"); v.put("cool_enabled", "1"); v.put("cool_above_f", "75");
        v.put("seat_drv", "3"); v.put("vent_drv", "3"); v.put("last_temp_f", "42");
        v.put("heat_t1", "50"); v.put("heat_t2", "38"); v.put("heat_t3", "25");
        v.put("vent_t1", "75"); v.put("vent_t2", "85"); v.put("vent_t3", "95");
        if (unit != null) v.put("car_unit", unit);
        return v;
    }
    static LayoutTest.UiHarness open(Map<String, String> v) {
        LayoutTest.UiHarness a = Robolectric.buildActivity(LayoutTest.UiHarness.class).get();
        a.applyValues(v); a.buildScreen();
        return a;
    }
    static View root(LayoutTest.UiHarness a) {
        View r = ((ViewGroup) a.findViewById(android.R.id.content)).getChildAt(0);
        LayoutTest.layout(r, 1280, 407);
        return r;
    }
    // Every word and spoken description on screen, hidden pages included.
    static void words(View v, StringBuilder out) {
        if (v instanceof android.widget.TextView) out.append(((android.widget.TextView) v).getText()).append('\n');
        if (v.getContentDescription() != null) out.append(v.getContentDescription()).append('\n');
        if (v instanceof ViewGroup) for (int i = 0; i < ((ViewGroup) v).getChildCount(); i++) words(((ViewGroup) v).getChildAt(i), out);
    }
    static String words(LayoutTest.UiHarness a) { StringBuilder s = new StringBuilder(); words(root(a), s); return s.toString(); }

    @Test public void fahrenheitCarShowsOnlyF() {
        LayoutTest.UiHarness a = open(saved("2"));
        String all = words(a);
        assertFalse(all, all.contains("°C")); assertFalse(all.contains("Celsius"));
        assertEquals("Below 59 °F", a.thrLabel.getText().toString());
        assertEquals("38°F", a.heatHeadTemp[1].getText().toString());
        assertEquals("Last start 42 °F → heating", a.statusLabel.getText().toString());
        assertEquals(View.GONE, a.unitRow.getVisibility());
    }
    @Test public void celsiusCarShowsOnlyC() {
        LayoutTest.UiHarness a = open(saved("1"));
        a.heatSteps = true; a.ventSteps = true; a.refresh(); a.statusLabel.setText(a.lastStartText());
        String all = words(a);
        assertFalse(all, all.contains("°F")); assertFalse(all.contains("Fahrenheit"));
        assertEquals("10°C", a.heatHeadTemp[0].getText().toString());
        assertEquals("4°C", a.heatHeadTemp[1].getText().toString());
        assertEquals("-4°C", a.heatHeadTemp[2].getText().toString());
        assertEquals("24°C", a.ventHeadTemp[0].getText().toString());
        assertEquals("29°C", a.ventHeadTemp[1].getText().toString());
        assertEquals("35°C", a.ventHeadTemp[2].getText().toString());
        assertEquals("Below 15 °C", a.thrLabel.getText().toString());
        assertTrue(a.statusLabel.getText().toString().startsWith("Last start 6 °C"));
    }
    @Test public void missingAndOddUnitsUseTheSetting() {
        for (String unit : new String[] {null, "", "0", "3", "255", "x"}) {
            Map<String, String> v = saved(unit);
            LayoutTest.UiHarness a = open(v);
            assertEquals(unit, "Below 59 °F", a.thrLabel.getText().toString());
            assertEquals(View.VISIBLE, a.unitRow.getVisibility());
            a.unitBtn.performClick();
            assertEquals("Below 15 °C", a.thrLabel.getText().toString());
            assertTrue(a.statusLabel.getText().toString().startsWith("Last start 6 °C"));
            v.put("ui_temp_is_c", "1");
            assertEquals("Below 15 °C", open(v).thrLabel.getText().toString());
        }
        // The car's unit beats the setting.
        Map<String, String> v = saved("2"); v.put("ui_temp_is_c", "1");
        assertEquals("Below 59 °F", open(v).thrLabel.getText().toString());
    }
    // Opening, switching units and saving without touching a temperature changes nothing.
    @Test public void switchingUnitsKeepsSavedNumbers() {
        LayoutTest.UiHarness a = open(saved("2"));
        find(a, "Save"); String before = a.sent.get(0);
        for (String unit : new String[] {"1", "2", "1"}) { Map<String, String> m = saved(unit); a.applyCarValues(m); }
        assertEquals(1, a.carUnit); assertEquals("All changes saved", a.saveState.getText().toString());
        find(a, "Save"); assertEquals(before, a.sent.get(1));
    }
    @Test public void unitSettingHidesOnceTheCarReports() {
        LayoutTest.UiHarness a = open(saved(null));
        assertEquals(View.VISIBLE, a.unitRow.getVisibility());
        a.applyCarValues(saved("2"));
        assertEquals(View.GONE, a.unitRow.getVisibility());
    }
    public static class CopyHarness extends LayoutTest.UiHarness {
        volatile String reply; 
        final java.util.concurrent.CountDownLatch gate = new java.util.concurrent.CountDownLatch(1);
        @Override String runRoot(String cmd) {
            try { gate.await(); } catch (InterruptedException e) { return "ERR"; }
            return reply;
        }
    }
    @Test public void copyButtonSaysWritingThenTheResult() throws Exception {
        String[][] cases = {{"COPIED /storage/usb0", "Done."}, {"NOLOG", "No log yet"}, {"", "Not copied"}};
        for (String[] c : cases) {
            CopyHarness a = Robolectric.buildActivity(CopyHarness.class).get();
            a.applyValues(saved("2")); a.buildScreen(); a.reply = c[0];
            a.copyBtn.performClick();
            assertTrue(a.copyBtn.getText().toString().startsWith("Writing to USB"));
            a.gate.countDown();
            for (int i = 0; i < 200 && a.copying; i++) { Thread.sleep(10); Robolectric.flushForegroundThreadScheduler(); }
            assertTrue(a.copyBtn.getText().toString(), a.copyBtn.getText().toString().startsWith(c[1]));
        }
    }
    static void find(LayoutTest.UiHarness a, String text) { LayoutTest.find(root(a), text).performClick(); }

    // Every C number is true for the service: it reads C as c*9/5+32 (toward zero).
    @Test public void shownCelsiusLimitsMatchWhatTheServiceDoes() {
        for (int f = 0; f <= 120; f++) {
            int below = MainActivity.belowC(f), above = MainActivity.aboveC(f);
            for (int c = -40; c <= 60; c++) {
                int read = c * 9 / 5 + 32;
                assertEquals("heat " + f + "F at " + c + "C", c < below, read < f);
                assertEquals("vent " + f + "F at " + c + "C", c > above, read > f);
            }
        }
        for (int c = -40; c <= 60; c++) {
            assertEquals(c, MainActivity.nearestC(MainActivity.cToF(c)));
            assertEquals(c, MainActivity.belowC(MainActivity.cToF(c)));
            assertEquals(c, MainActivity.aboveC(MainActivity.cToF(c)));
        }
    }
    // Plus and minus move exactly 1 C or not at all, for every step, from any saved F values.
    @Test public void celsiusButtonsNeverJumpOrBreakOrder() {
        LayoutTest.UiHarness a = open(saved("1"));
        java.util.Random random = new java.util.Random(7);
        for (int run = 0; run < 20000; run++) {
            boolean heat = random.nextBoolean();
            int[] t = heat ? a.heatT : a.ventT;
            if (run % 200 == 0) {   // fresh F values, often only 1 F apart
                int base = 2 + random.nextInt(heat ? 70 : 100);
                int gap = 1 + random.nextInt(run % 400 == 0 ? 2 : 8);
                for (int i = 0; i < 3; i++) t[i] = heat ? Math.min(80, base + (2 - i) * gap) - (base + 2 * gap > 80 ? i * 1 : 0) : base + i * gap;
                if (heat && !(t[0] > t[1] && t[1] > t[2])) { t[0] = 50; t[1] = 38; t[2] = 25; }
                a.refresh();
            }
            int i = random.nextInt(3), delta = random.nextBoolean() ? 1 : -1;
            int shown = a.limit(t[i], heat); int[] old = t.clone();
            a.moveStep(heat, i, delta);
            int now = a.limit(t[i], heat);
            assertTrue(now == shown + delta || (now == shown && t[i] == old[i]));
            for (int j = 0; j < 3; j++) if (j != i) assertEquals(old[j], t[j]);
            assertTrue(heat ? t[0] > t[1] && t[1] > t[2] : t[0] < t[1] && t[1] < t[2]);
            assertTrue(t[i] >= 0 && t[i] <= (heat ? 80 : 120));
        }
        // Not stuck: with room, ten presses move ten degrees and ten back return.
        a.heatT[0] = 50; a.heatT[1] = 38; a.heatT[2] = 25; a.refresh();
        for (int k = 0; k < 10; k++) a.heatPlus[0].performClick();
        assertEquals("20°C", a.heatHeadTemp[0].getText().toString());
        for (int k = 0; k < 10; k++) a.heatMinus[0].performClick();
        assertEquals("10°C", a.heatHeadTemp[0].getText().toString()); assertEquals(50, a.heatT[0]);
    }
    @Test public void celsiusSlidersMoveInWholeDegrees() {
        LayoutTest.UiHarness a = open(saved("1"));
        assertEquals(27, a.heatSlider().getMax() + a.sliderMin());
        assertEquals(49, a.ventSlider().getMax() + a.sliderMin());
        assertEquals(15, a.heatSlider().getProgress() + a.sliderMin());
        assertEquals(59, a.thresholdF);                       // showing it changed nothing
        for (int p = 0; p <= a.heatSlider().getMax(); p++) {
            a.thresholdF = a.sliderToF(p); a.refresh();
            assertEquals(p, a.heatSlider().getProgress());
            assertEquals("Below " + (p - 18) + " °C", a.thrLabel.getText().toString());
            assertTrue(a.thresholdF >= 0 && a.thresholdF <= 80);
        }
        for (int p = 0; p <= a.ventSlider().getMax(); p++) {
            a.coolAboveF = a.sliderToF(p); a.refresh();
            assertEquals(p, a.ventSlider().getProgress());
            assertTrue(a.coolAboveF >= 0 && a.coolAboveF <= 120);
        }
    }
    @Test public void warningUsesTheShownUnit() {
        LayoutTest.UiHarness a = open(saved("1"));
        a.coolAboveF = 50; find(a, "Save");
        assertTrue(a.sent.isEmpty());
        assertEquals("Ventilation must start above where heating starts (15 °C)",
                org.robolectric.shadows.ShadowToast.getTextOfLatestToast());
    }
    @Test public void celsiusAndUnknownScreensFit() {
        for (String unit : new String[] {"1", null}) for (boolean steps : new boolean[] {false, true}) for (int h : new int[] {407, 390}) {
            Map<String, String> v = saved(unit); v.put("ui_temp_is_c", "1"); v.put("last_temp_f", "-31");
            LayoutTest.UiHarness a = open(v);
            a.heatSteps = steps; a.ventSteps = steps; a.refresh();
            View r = root(a); LayoutTest.layout(r, 1280, h);
            LayoutTest.fits(r, a, 1280, h, "C main");
            a.showSettings(true); LayoutTest.layout(r, 1280, h);
            LayoutTest.fits(r, a, 1280, h, "C settings");
        }
    }
    @Test public void lateRefreshKeepsACommandMessage() {
        LayoutTest.UiHarness a = open(saved(null));
        a.applyCarValues(saved("1"));
        assertTrue(a.statusLabel.getText().toString().startsWith("Last start 6 °C"));
        a.statusLabel.setText("Settings save was not confirmed.");
        a.applyCarValues(saved("2"));
        assertEquals("Settings save was not confirmed.", a.statusLabel.getText().toString());
        assertEquals("Below 59 °F", a.thrLabel.getText().toString());
    }
}
