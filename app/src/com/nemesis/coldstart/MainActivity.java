package com.nemesis.coldstart;

import android.app.Activity;
import android.graphics.Color;
import android.os.Bundle;
import android.view.Gravity;
import android.view.View;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.view.Window;
import android.widget.ScrollView;
import android.widget.SeekBar;
import android.widget.TextView;
import android.widget.Toast;
import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.util.ArrayList;
import java.util.concurrent.atomic.AtomicBoolean;

/**
 * Auto Seat settings. Writes one-value config files (read by the autoseat.heat
 * NEMESIS service) through the privileged `nemesis root` channel, so this
 * ordinary-uid app can persist to /data/nemesis/state.
 *
 * 3.1 layout (written with Claude, Nov 2026): one screen, no tabs. Heating and
 * ventilation side by side, Save always in the header, levels picked directly,
 * rarely used settings behind the gear. Settings files, seat commands, Apply,
 * Test and All Off behave exactly as in 2.0.
 *
 * 3.2.0 (written with Claude, Dec 2026): temperature steps. Each side has a
 * "One level / Steps" switch. One level is the 3.1.3 screen and behaviour. Steps
 * shows three columns (heating: Cool, Cold, Freezing; ventilation: Warm, Hot,
 * Very hot), each with its own temperature (- / +) and a level per seat (tap to
 * change). The column the last start's temperature falls in is outlined green.
 * All Off moved into the header so the step grid fits the car's 407 dp window.
 */
public class MainActivity extends Activity {

    static final String STATE = "/data/nemesis/state/coldstart.heat";
    static final String NEM = "/system/xbin/nemesis";
    static final String[] SEAT = { "Off", "Low", "Med", "High" };
    static final String[] HEAT_STEP = { "Cool", "Cold", "Freezing" };
    static final String[] VENT_STEP = { "Warm", "Hot", "Very hot" };
    static final int NO_TEMP = Integer.MIN_VALUE;

    String loadError = "";
    boolean enabled = true;
    int thresholdF = 50;      // trigger when outside temp is below this
    boolean wheel = true;
    int seatDrv = 0;          // 0..3
    int seatPass = 0;         // 0..3
    boolean uiTempIsC = false; // dashboard shows Celsius (affects fallback temp source)
    boolean coolEnabled = false;
    int coolAboveF = 75;
    int ventDrv = 0;
    int ventPass = 0;
    boolean diag = false;      // optional persistent diagnostic logging (default off)
    boolean dirty = false;     // settings changed since load or last successful save

    // 3.2.0 temperature steps. Same starting values as the background service.
    boolean heatSteps = false, ventSteps = false;
    final int[] heatT = {50, 38, 25}, heatDrv = {1, 2, 3}, heatPas = {0, 1, 2}, heatWhl = {0, 1, 1};
    final int[] ventT = {75, 85, 95}, ventStepDrv = {1, 2, 3}, ventStepPas = {0, 0, 1};
    boolean passBuckled = true;   // 3.3.3: passenger only when seated and buckled
    Button passBtn, tapped;
    int lastTempF = NO_TEMP;   // outside temperature of the last start, from the service
    int carUnit = 0;           // 3.4.0: 1 = car shows C, 2 = F, 0 = not known yet

    TextView thrLabel, coolLabel, statusLabel, saveState;
    LinearLayout unitRow;      // shown only until the car reports its unit
    Button saveBtn, gearBtn, enBtn, unitBtn, diagBtn, allOffBtn;
    Button heatTestBtn, ventTestBtn, applyDrvVent, applyPassVent, applyDrvHeat, applyPassHeat;
    Button[] drvHeatSeg, passHeatSeg, drvVentSeg, passVentSeg, wheelSeg, coolSeg;
    Button heatOneBtn, heatStepsBtn, ventOneBtn, ventStepsBtn;
    LinearLayout heatOneBody, heatStepsBody, ventOneBody, ventStepsBody;
    Button[] heatDrvCells, heatPasCells, heatWhlCells, ventDrvCells, ventPasCells;
    final Button[] heatMinus = new Button[3], heatPlus = new Button[3], ventMinus = new Button[3], ventPlus = new Button[3];
    final LinearLayout[] heatHeads = new LinearLayout[3], ventHeads = new LinearLayout[3];
    final TextView[] heatHeadName = new TextView[3], heatHeadTemp = new TextView[3];
    final TextView[] ventHeadName = new TextView[3], ventHeadTemp = new TextView[3];
    final ArrayList<Button> commandButtons = new ArrayList<Button>();
    static final AtomicBoolean commandBusy = new AtomicBoolean(false);

    @Override
    protected void onCreate(Bundle b) {
        super.onCreate(b);
        requestWindowFeature(Window.FEATURE_NO_TITLE);
        getWindow().setBackgroundDrawable(new android.graphics.drawable.ColorDrawable(Color.rgb(9, 11, 15)));
        TextView loading = new TextView(this);
        loading.setText("Loading Auto Seat settings...");
        loading.setTextColor(Color.WHITE);
        loading.setPadding(dp(20), dp(20), dp(20), dp(20));
        setContentView(loading);
        new Thread(new Runnable() {
            public void run() {
                loadConfig();
                runOnUiThread(new Runnable() {
                    public void run() { buildScreen(); }
                });
            }
        }).start();
    }

    static final int HEAT = Color.rgb(198, 40, 40);
    static final int BLUE = Color.rgb(6, 73, 219);
    static final int GRAPHITE = Color.rgb(41, 44, 52);
    static final int OFF_SEL = Color.rgb(74, 79, 91);
    static final int COLUMN = Color.rgb(35, 38, 45);
    static final int TEXT = Color.rgb(243, 241, 233);
    static final int NOW = Color.rgb(60, 207, 134);          // green: the step the last start used
    static final int[] HEAT_LEVEL = { GRAPHITE, Color.rgb(112, 36, 36), Color.rgb(158, 38, 38), HEAT };
    static final int[] VENT_LEVEL = { GRAPHITE, Color.rgb(24, 52, 112), Color.rgb(16, 62, 168), BLUE };
    SeekBar heatBar, ventBar;
    SeekBar heatSlider() { return heatBar; }
    SeekBar ventSlider() { return ventBar; }
    static final int SLIDER = 48; // dp; tall enough for the whole thumb on the car
    static final int ROW = 48;   // dp; every touch target is at least 48 dp
    static final int HEAD = 52;  // dp; step temperature row
    LinearLayout mainPage, settingsPage;
    ScrollView bodyScroll;

    void buildScreen() {
        commandButtons.clear();
        LinearLayout frame = column(0);
        frame.setPadding(dp(16), dp(10), dp(16), dp(10));
        android.graphics.drawable.GradientDrawable card = new android.graphics.drawable.GradientDrawable(
                android.graphics.drawable.GradientDrawable.Orientation.TL_BR,
                new int[] {Color.rgb(45, 48, 56), Color.rgb(31, 34, 40)});
        card.setCornerRadius(dp(20));
        card.setStroke(dp(1), Color.rgb(88, 93, 104));
        frame.setBackground(card);

        // Header: icon, name + save state + status, All Off, Save, gear, Close.
        LinearLayout heading = new LinearLayout(this);
        heading.setGravity(Gravity.CENTER_VERTICAL);
        ImageView icon = new ImageView(this);
        icon.setImageResource(getResources().getIdentifier("auto_seat", "drawable", getPackageName()));
        icon.setContentDescription("Auto Seat");
        LinearLayout.LayoutParams ip = new LinearLayout.LayoutParams(dp(44), dp(44));
        ip.setMargins(0, 0, dp(12), 0);
        heading.addView(icon, ip);
        LinearLayout brand = column(0);
        TextView name = new TextView(this);
        name.setText("Auto Seat"); name.setTextColor(Color.WHITE); name.setTextSize(22);
        brand.addView(name);
        LinearLayout sub = new LinearLayout(this);
        sub.setGravity(Gravity.CENTER_VERTICAL);
        saveState = hint("");
        saveState.setPadding(0, 0, 0, 0);
        saveState.setSingleLine(true);
        sub.addView(saveState, new LinearLayout.LayoutParams(-2, -2));
        statusLabel = hint("");
        statusLabel.setPadding(dp(12), 0, 0, 0);
        statusLabel.setSingleLine(true);
        statusLabel.setEllipsize(android.text.TextUtils.TruncateAt.END);
        sub.addView(statusLabel, new LinearLayout.LayoutParams(0, -2, 1));
        brand.addView(sub, new LinearLayout.LayoutParams(-1, -2));
        heading.addView(brand, new LinearLayout.LayoutParams(0, -2, 1));
        allOffBtn = command("All Off", new Runnable() { public void run() { allOff(); }});
        allOffBtn.setContentDescription("All Off: both seats and the steering wheel");
        heading.addView(allOffBtn, sized(110, 0, 8));
        saveBtn = command("Save", new Runnable() { public void run() { saveConfig(); }});
        styleButton(saveBtn, BLUE);
        heading.addView(saveBtn, sized(140, 0, 8));
        gearBtn = control("Settings", new Runnable() { public void run() { showSettings(settingsPage.getVisibility() != View.VISIBLE); }});
        heading.addView(gearBtn, sized(120, 0, 8));
        Button close = control("Close", new Runnable() { public void run() { finish(); }});
        heading.addView(close, sized(96, 0, 0));
        frame.addView(heading, new LinearLayout.LayoutParams(-1, dp(52)));
        frame.addView(gap(8));

        // Main page: heating column and ventilation column side by side.
        mainPage = new LinearLayout(this);
        mainPage.setOrientation(LinearLayout.HORIZONTAL);

        LinearLayout heat = panel();
        heatOneBtn = control("One level", new Runnable() { public void run() { heatSteps = false; changed(); }});
        heatStepsBtn = control("Steps", new Runnable() { public void run() { heatSteps = true; changed(); }});
        heatTestBtn = command("Test now", new Runnable() { public void run() { testHeating(); }});
        styleButton(heatTestBtn, HEAT);
        heat.addView(titleRow("Heating", Color.rgb(255, 138, 128), heatOneBtn, heatStepsBtn, heatTestBtn));
        heatOneBody = column(0);
        thrLabel = new TextView(this);
        heatBar = slider(80, thresholdF, HEAT, "Heating threshold", new Slide() {
            public void moved(int value) { thresholdF = sliderToF(value); changed(); }
        });
        heatOneBody.addView(sliderRow(heatBar, thrLabel));
        drvHeatSeg = levels(new Pick() { public void picked(int v) { seatDrv = v; changed(); }});
        applyDrvHeat = command("Apply", new Runnable() { public void run() { applyHeat(true); }});
        heatOneBody.addView(seatRow("Driver", drvHeatSeg, applyDrvHeat));
        passHeatSeg = levels(new Pick() { public void picked(int v) { seatPass = v; changed(); }});
        applyPassHeat = command("Apply", new Runnable() { public void run() { applyHeat(false); }});
        heatOneBody.addView(seatRow("Passenger", passHeatSeg, applyPassHeat));
        wheelSeg = onOff(new Pick() { public void picked(int v) { wheel = v == 1; changed(); }});
        heatOneBody.addView(seatRow("Wheel", wheelSeg, null));
        heat.addView(heatOneBody, new LinearLayout.LayoutParams(-1, -2));
        heatStepsBody = column(0);
        heatStepsBody.addView(stepHeadRow(true));
        heatDrvCells = stepCells(heatDrv, 3);
        heatStepsBody.addView(cellRow("Driver", heatDrvCells));
        heatPasCells = stepCells(heatPas, 3);
        heatStepsBody.addView(cellRow("Passenger", heatPasCells));
        heatWhlCells = stepCells(heatWhl, 1);
        heatStepsBody.addView(cellRow("Wheel", heatWhlCells));
        heat.addView(heatStepsBody, new LinearLayout.LayoutParams(-1, -2));

        LinearLayout vent = panel();
        ventOneBtn = control("One level", new Runnable() { public void run() { ventSteps = false; changed(); }});
        ventStepsBtn = control("Steps", new Runnable() { public void run() { ventSteps = true; changed(); }});
        ventTestBtn = command("Test now", new Runnable() { public void run() { testVentilation(); }});
        styleButton(ventTestBtn, BLUE);
        vent.addView(titleRow("Ventilation", Color.rgb(138, 176, 255), ventOneBtn, ventStepsBtn, ventTestBtn));
        ventOneBody = column(0);
        coolLabel = new TextView(this);
        ventBar = slider(120, coolAboveF, BLUE, "Ventilation threshold", new Slide() {
            public void moved(int value) { coolAboveF = sliderToF(value); changed(); }
        });
        ventOneBody.addView(sliderRow(ventBar, coolLabel));
        drvVentSeg = levels(new Pick() { public void picked(int v) { ventDrv = v; changed(); }});
        applyDrvVent = command("Apply", new Runnable() { public void run() { applyVent(true); }});
        ventOneBody.addView(seatRow("Driver", drvVentSeg, applyDrvVent));
        passVentSeg = levels(new Pick() { public void picked(int v) { ventPass = v; changed(); }});
        applyPassVent = command("Apply", new Runnable() { public void run() { applyVent(false); }});
        ventOneBody.addView(seatRow("Passenger", passVentSeg, applyPassVent));
        coolSeg = onOff(new Pick() { public void picked(int v) { coolEnabled = v == 1; changed(); }});
        ventOneBody.addView(seatRow("Automatic", coolSeg, null));
        vent.addView(ventOneBody, new LinearLayout.LayoutParams(-1, -2));
        ventStepsBody = column(0);
        ventStepsBody.addView(stepHeadRow(false));
        ventDrvCells = stepCells(ventStepDrv, 3);
        ventStepsBody.addView(cellRow("Driver", ventDrvCells));
        ventPasCells = stepCells(ventStepPas, 3);
        ventStepsBody.addView(cellRow("Passenger", ventPasCells));
        vent.addView(ventStepsBody, new LinearLayout.LayoutParams(-1, -2));

        LinearLayout.LayoutParams hp = new LinearLayout.LayoutParams(0, -2, 1);
        hp.setMargins(0, 0, dp(6), 0);
        mainPage.addView(heat, hp);
        LinearLayout.LayoutParams vp = new LinearLayout.LayoutParams(0, -2, 1);
        vp.setMargins(dp(6), 0, 0, 0);
        mainPage.addView(vent, vp);

        // Settings page (behind the gear): rarely changed options.
        settingsPage = panel();
        enBtn = control("", new Runnable() { public void run() { enabled = !enabled; changed(); }});
        settingsPage.addView(settingRow("Automatic on every start", "Heat or ventilate by outside temperature each time the car starts", enBtn), new LinearLayout.LayoutParams(-1, dp(52)));
        unitBtn = control("", new Runnable() { public void run() { uiTempIsC = !uiTempIsC; boolean wasLast = showsLastStart(); changed(); if (wasLast) statusLabel.setText(lastStartText()); }});
        unitRow = settingRow("Temperature unit", "", unitBtn);
        ((TextView) ((LinearLayout) unitRow.getChildAt(0)).getChildAt(1))
                .setText("The car has not reported its unit yet. Choose what your dashboard shows.");
        settingsPage.addView(unitRow, new LinearLayout.LayoutParams(-1, dp(52)));
        diagBtn = control("", new Runnable() { public void run() { diag = !diag; changed(); }});
        settingsPage.addView(settingRow("Diagnostic logging", "Record startup and command details", diagBtn), new LinearLayout.LayoutParams(-1, dp(52)));
        passBtn = control("", new Runnable() { public void run() { passBuckled = !passBuckled; changed(); }});
        settingsPage.addView(settingRow("Passenger seat on automatic", "Buckled: only with someone seated and belted. No seat heat under a child seat.", passBtn), new LinearLayout.LayoutParams(-1, dp(52)));
        copyBtn = control("Copy diagnostic log to USB", new Runnable() { public void run() { copyLogToUsb(); }});
        settingsPage.addView(copyBtn, testParams());

        bodyScroll = new ScrollView(this);
        bodyScroll.setFillViewport(false);
        LinearLayout content = column(0);
        content.addView(mainPage, new LinearLayout.LayoutParams(-1, -2));
        content.addView(settingsPage, new LinearLayout.LayoutParams(-1, -2));
        settingsPage.setVisibility(View.GONE);
        bodyScroll.addView(content, new ScrollView.LayoutParams(-1, -2));
        frame.addView(bodyScroll, new LinearLayout.LayoutParams(-1, 0, 1));

        FrameLayout backdrop = new FrameLayout(this);
        backdrop.setBackgroundColor(Color.rgb(9, 11, 15));
        backdrop.setPadding(dp(12), dp(8), dp(12), dp(8));
        int available = getResources().getDisplayMetrics().widthPixels - dp(24);
        backdrop.addView(frame, new FrameLayout.LayoutParams(Math.min(dp(1320), available), -1, Gravity.CENTER));
        setContentView(backdrop);
        dirty = false;
        refresh();
        statusLabel.setText(lastStartText());
        if (loadError.length() > 0) statusLabel.setText(loadError);
        ready = true;
    }

    // 3.4.0: coming back to an app that stayed open picks up the car's unit and the
    // last start's temperature again. Settings on screen are left alone.
    boolean ready = false;
    @Override
    protected void onResume() {
        super.onResume();
        if (!ready || loadError.length() > 0) return;
        new Thread(new Runnable() {
            public void run() {
                final String result = runRootBounded(SeatCommands.read());
                if (result.startsWith("ERR") || !result.contains("CONFIG_READ")) return;
                runOnUiThread(new Runnable() {
                    public void run() { applyCarValues(parse(result)); }
                });
            }
        }).start();
    }
    void applyCarValues(java.util.Map<String, String> values) {
        int unitNow = storedInt(values, "car_unit", 0), tempNow = storedInt(values, "last_temp_f", NO_TEMP);
        if (unitNow == carUnit && tempNow == lastTempF) return;
        // Never write over a command's progress or error message.
        boolean showingLastStart = showsLastStart();
        carUnit = unitNow; lastTempF = tempNow;
        refresh();
        if (showingLastStart) statusLabel.setText(lastStartText());
    }
    static java.util.Map<String, String> parse(String result) {
        java.util.Map<String, String> values = new java.util.HashMap<String, String>();
        for (String line : result.split("\n")) {
            int equal = line.indexOf('=');
            if (equal > 0) values.put(line.substring(0, equal), line.substring(equal + 1).trim());
        }
        return values;
    }

    interface Pick { void picked(int value); }
    interface Slide { void moved(int value); }

    void changed() { dirty = true; refresh(); }

    void showSettings(boolean show) {
        settingsPage.setVisibility(show ? View.VISIBLE : View.GONE);
        mainPage.setVisibility(show ? View.GONE : View.VISIBLE);
        gearBtn.setText(show ? "Done" : "Settings");
        styleButton(gearBtn, show ? BLUE : GRAPHITE);
        bodyScroll.scrollTo(0, 0);
    }

    Button control(String text, final Runnable action) {
        Button b = new Button(this); b.setText(text); styleButton(b, GRAPHITE);
        b.setOnClickListener(new View.OnClickListener() { public void onClick(View v) { action.run(); }});
        return b;
    }
    Button command(String text, Runnable action) {
        final Button[] self = new Button[1];
        self[0] = control(text, new Runnable() { public void run() { tapped = self[0]; action.run(); tapped = null; }});
        commandButtons.add(self[0]); return self[0];
    }
    LinearLayout.LayoutParams testParams() {
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(-1, dp(ROW));
        p.setMargins(0, dp(6), 0, 0); return p;
    }
    LinearLayout.LayoutParams sized(int widthDp, int left, int right) {
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(dp(widthDp), dp(ROW));
        p.setMargins(dp(left), 0, dp(right), 0); return p;
    }
    LinearLayout column(int pad) {
        LinearLayout c = new LinearLayout(this);
        c.setOrientation(LinearLayout.VERTICAL);
        c.setPadding(dp(pad), dp(pad), dp(pad), dp(pad));
        return c;
    }
    LinearLayout panel() {
        LinearLayout p = column(12);
        android.graphics.drawable.GradientDrawable bg = new android.graphics.drawable.GradientDrawable();
        bg.setColor(COLUMN); bg.setCornerRadius(dp(14));
        p.setBackground(bg);
        return p;
    }
    // 3.2.0: title, One level / Steps switch, and Test now share the top row of each side.
    LinearLayout titleRow(String name, int color, Button one, Button steps, Button test) {
        LinearLayout row = new LinearLayout(this);
        row.setGravity(Gravity.CENTER_VERTICAL);
        TextView t = new TextView(this);
        t.setText(name); t.setTextColor(color); t.setTextSize(19);
        t.setTypeface(android.graphics.Typeface.DEFAULT_BOLD);
        row.addView(t, new LinearLayout.LayoutParams(dp(124), -2));
        row.addView(one, sized(100, 0, 4));
        row.addView(steps, sized(84, 0, 0));
        row.addView(new View(this), new LinearLayout.LayoutParams(0, dp(ROW), 1));
        row.addView(test, sized(112, 8, 0));
        LinearLayout wrap = column(0);
        wrap.addView(row, new LinearLayout.LayoutParams(-1, dp(ROW)));
        return wrap;
    }
    // One level: slider and threshold under the title (the 3.1.3 slider, unchanged).
    LinearLayout sliderRow(SeekBar slider, TextView value) {
        LinearLayout row = new LinearLayout(this);
        row.setGravity(Gravity.CENTER_VERTICAL);
        row.addView(slider, new LinearLayout.LayoutParams(0, dp(SLIDER), 1));
        value.setTextColor(TEXT); value.setTextSize(16);
        value.setPadding(dp(8), 0, 0, 0);
        value.setGravity(Gravity.RIGHT);     // fixed width, so the slider never shifts as the number changes
        row.addView(value, new LinearLayout.LayoutParams(dp(124), -2));
        return row;
    }
    SeekBar slider(int max, int value, int color, String description, final Slide slide) {
        SeekBar s = new SeekBar(this);
        s.setMax(max); s.setProgress(value);
        s.setContentDescription(description);
        s.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener() {
            public void onProgressChanged(SeekBar bar, int v, boolean user) { if (user) slide.moved(v); }
            public void onStartTrackingTouch(SeekBar bar) {}
            public void onStopTrackingTouch(SeekBar bar) {}
        });
        tintSlider(s, color);
        return s;
    }
    Button[] segments(String[] labels, final Pick pick) {
        Button[] row = new Button[labels.length];
        for (int i = 0; i < labels.length; i++) {
            final int value = i;
            row[i] = control(labels[i], new Runnable() { public void run() { pick.picked(value); }});
        }
        return row;
    }
    Button[] levels(Pick pick) { return segments(SEAT, pick); }
    Button[] onOff(Pick pick) { return segments(new String[] {"Off", "On"}, pick); }
    LinearLayout seatRow(String label, Button[] choices, Button apply) {
        LinearLayout row = new LinearLayout(this);
        row.setGravity(Gravity.CENTER_VERTICAL);
        row.setPadding(0, dp(6), 0, 0);
        TextView name = new TextView(this);
        name.setText(label); name.setTextColor(TEXT); name.setTextSize(16);
        row.addView(name, new LinearLayout.LayoutParams(dp(96), -2));
        for (int i = 0; i < choices.length; i++) {
            LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(0, dp(ROW), 1);
            p.setMargins(i == 0 ? 0 : dp(3), 0, dp(3), 0);
            choices[i].setPadding(dp(4), 0, dp(4), 0);
            row.addView(choices[i], p);
        }
        if (choices.length == 2)          // keep On/Off the same width as two level buttons
            row.addView(new View(this), new LinearLayout.LayoutParams(0, dp(ROW), 2));
        LinearLayout.LayoutParams ap = new LinearLayout.LayoutParams(dp(84), dp(ROW));
        ap.setMargins(dp(5), 0, 0, 0);
        if (apply != null) { apply.setPadding(dp(4), 0, dp(4), 0); row.addView(apply, ap); }
        else row.addView(new View(this), ap);
        LinearLayout wrap = column(0);
        wrap.addView(row, new LinearLayout.LayoutParams(-1, dp(ROW + 6)));
        return wrap;
    }

    // ---- 3.2.0 step grid -------------------------------------------------
    // Each cell is a button that steps through Off, Low, Med, High (wheel: Off, On).
    Button[] stepCells(final int[] values, final int max) {
        Button[] cells = new Button[3];
        for (int i = 0; i < 3; i++) {
            final int k = i;
            cells[i] = control("", new Runnable() { public void run() { values[k] = (values[k] + 1) % (max + 1); changed(); }});
        }
        return cells;
    }
    LinearLayout cellRow(String label, Button[] cells) {
        LinearLayout row = new LinearLayout(this);
        row.setGravity(Gravity.CENTER_VERTICAL);
        row.setPadding(0, dp(6), 0, 0);
        TextView name = new TextView(this);
        name.setText(label); name.setTextColor(TEXT); name.setTextSize(16);
        row.addView(name, new LinearLayout.LayoutParams(dp(96), -2));
        for (int i = 0; i < cells.length; i++) {
            LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(0, dp(ROW), 1);
            p.setMargins(i == 0 ? 0 : dp(3), 0, i == cells.length - 1 ? 0 : dp(3), 0);
            cells[i].setPadding(dp(4), 0, dp(4), 0);
            row.addView(cells[i], p);
        }
        LinearLayout wrap = column(0);
        wrap.addView(row, new LinearLayout.LayoutParams(-1, dp(ROW + 6)));
        return wrap;
    }
    // Step names and temperatures, each with - and + to move that step's temperature.
    LinearLayout stepHeadRow(final boolean heat) {
        LinearLayout row = new LinearLayout(this);
        row.setGravity(Gravity.CENTER_VERTICAL);
        row.setPadding(0, dp(6), 0, 0);
        TextView label = hint("Outside\n" + (heat ? "below" : "above"));
        label.setPadding(0, 0, 0, 0);
        row.addView(label, new LinearLayout.LayoutParams(dp(96), -2));
        for (int i = 0; i < 3; i++) {
            final int k = i;
            LinearLayout cell = new LinearLayout(this);
            cell.setGravity(Gravity.CENTER_VERTICAL);
            Button minus = control("−", new Runnable() { public void run() { moveStep(heat, k, -1); }});
            Button plus = control("+", new Runnable() { public void run() { moveStep(heat, k, 1); }});
            flat(minus); flat(plus);
            LinearLayout middle = column(0);
            middle.setGravity(Gravity.CENTER);
            TextView name = new TextView(this);
            name.setTextSize(11); name.setGravity(Gravity.CENTER);
            name.setTypeface(android.graphics.Typeface.DEFAULT_BOLD);
            name.setMaxLines(1);   // not setSingleLine: centred single-line text scrolls sideways
            TextView temp = new TextView(this);
            temp.setTextSize(18); temp.setTextColor(Color.WHITE); temp.setGravity(Gravity.CENTER);
            temp.setTypeface(android.graphics.Typeface.DEFAULT_BOLD);
            temp.setMaxLines(1);
            name.setIncludeFontPadding(false); temp.setIncludeFontPadding(false);
            name.setPadding(0, 0, 0, 0); temp.setPadding(0, 0, 0, 0);
            middle.addView(name, new LinearLayout.LayoutParams(-1, dp(16)));
            middle.addView(temp, new LinearLayout.LayoutParams(-1, dp(24)));
            cell.addView(minus, new LinearLayout.LayoutParams(dp(44), dp(HEAD)));
            cell.addView(middle, new LinearLayout.LayoutParams(0, dp(HEAD), 1));
            cell.addView(plus, new LinearLayout.LayoutParams(dp(44), dp(HEAD)));
            LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(0, dp(HEAD), 1);
            p.setMargins(i == 0 ? 0 : dp(3), 0, i == 2 ? 0 : dp(3), 0);
            row.addView(cell, p);
            if (heat) { heatHeads[i] = cell; heatHeadName[i] = name; heatHeadTemp[i] = temp; heatMinus[i] = minus; heatPlus[i] = plus; }
            else { ventHeads[i] = cell; ventHeadName[i] = name; ventHeadTemp[i] = temp; ventMinus[i] = minus; ventPlus[i] = plus; }
        }
        LinearLayout wrap = column(0);
        wrap.addView(row, new LinearLayout.LayoutParams(-1, dp(HEAD + 6)));
        return wrap;
    }
    // ---- 3.4.0 temperature unit (written with Claude) ------------------------
    // Settings stay in F; only the screen changes. The car's unit wins; until it
    // is known, the "Temperature unit" setting is used.
    boolean showC() { return carUnit == 1 || (carUnit != 2 && uiTempIsC); }
    String unit() { return showC() ? "°C" : "°F"; }
    // Same whole-number conversion the service uses on a C reading (toward zero),
    // so "below 6 °C" means exactly that to the service.
    static int cToF(int c) { return c * 9 / 5 + 32; }
    static int nearestC(int f) { return Math.round((f - 32) * 5f / 9f); }
    // The C number for a heating "below" limit: the lowest whole C the car would NOT heat at.
    static int belowC(int f) { int c = nearestC(f) - 2; while (cToF(c) < f) c++; return c; }
    // For a ventilation "above" limit: the highest whole C the car would NOT ventilate at.
    static int aboveC(int f) { int c = nearestC(f) + 2; while (cToF(c) > f) c--; return c; }
    int limit(int f, boolean heat) { return !showC() ? f : heat ? belowC(f) : aboveC(f); }
    // A temperature that was read (not a limit).
    String reading(int f) { return (showC() ? nearestC(f) : f) + " " + unit(); }
    // Slider range on screen: the whole degrees whose F value is inside 0..top.
    int sliderMin() { return showC() ? -18 : 0; }          // -18 C = 0 F
    int sliderMax(int top) {
        if (!showC()) return top;
        int c = nearestC(top); while (cToF(c) > top) c--; return c;
    }
    void showSlider(SeekBar bar, int f, int top, boolean heat) {
        bar.setMax(sliderMax(top) - sliderMin());
        bar.setProgress(limit(f, heat) - sliderMin());
        bar.setContentDescription((heat ? "Heating" : "Ventilation") + " threshold, "
                + limit(f, heat) + (showC() ? " degrees Celsius" : " degrees Fahrenheit"));
    }
    int sliderToF(int progress) { int v = progress + sliderMin(); return showC() ? cToF(v) : v; }

    // Heating steps stay colder from left to right, ventilation steps hotter, at least 1 degree apart.
    void moveStep(boolean heat, int i, int delta) {
        int[] t = heat ? heatT : ventT;
        if (showC()) {
            // One whole C per press. Never pulled to a neighbour: if there is no
            // room in that direction, nothing changes.
            int c = limit(t[i], heat) + delta;
            int f = cToF(c);
            if (f < 0 || f > (heat ? 80 : 120)) return;
            int before = heat ? i + 1 : i - 1, after = heat ? i - 1 : i + 1;  // colder, hotter neighbour
            if (delta < 0 && before >= 0 && before < 3 && c <= limit(t[before], heat)) return;
            if (delta > 0 && after >= 0 && after < 3 && c >= limit(t[after], heat)) return;
            t[i] = f; changed();
            return;
        }
        int lo, hi;
        if (heat) { lo = i < 2 ? t[i + 1] + 1 : 0; hi = i > 0 ? t[i - 1] - 1 : 80; }
        else { lo = i > 0 ? t[i - 1] + 1 : 0; hi = i < 2 ? t[i + 1] - 1 : 120; }
        int v = clamp(t[i] + delta, lo, hi);
        if (v != t[i]) { t[i] = v; changed(); }
    }
    // Which step the last start's temperature falls in, with the settings on screen;
    // the same rule as the background service (heating first). -1: none.
    boolean heatWouldRun(int f) { return heatSteps ? f < heatT[0] : f < thresholdF; }
    int heatStepFor(int f) {
        int s = -1;
        if (f != NO_TEMP && heatSteps) for (int i = 0; i < 3; i++) if (f < heatT[i]) s = i;
        return s;
    }
    int ventStepFor(int f) {
        int s = -1;
        if (f != NO_TEMP && ventSteps && !heatWouldRun(f)) for (int i = 0; i < 3; i++) if (f > ventT[i]) s = i;
        return s;
    }
    // True while the status line holds the last-start text, even one made before a
    // setting on screen was changed.
    boolean showsLastStart() {
        String t = statusLabel.getText().toString();
        return loadError.length() == 0 && (t.startsWith("Last start ") || t.equals(lastStartText()));
    }
    String lastStartText() {
        if (lastTempF == NO_TEMP) return "Saved settings run automatically on every start.";
        String what;
        int h = heatStepFor(lastTempF), v = ventStepFor(lastTempF);
        if (h >= 0) what = HEAT_STEP[h] + " heating step";
        else if (!heatSteps && lastTempF < thresholdF) what = "heating";
        else if (v >= 0) what = VENT_STEP[v] + " ventilation step";
        else if (!ventSteps && coolEnabled && lastTempF > coolAboveF) what = "ventilation";
        else what = "no seat change";
        return "Last start " + reading(lastTempF) + " → " + what;
    }
    void flat(Button b) {
        android.graphics.drawable.StateListDrawable states = new android.graphics.drawable.StateListDrawable();
        android.graphics.drawable.GradientDrawable pressed = new android.graphics.drawable.GradientDrawable();
        pressed.setColor(Color.rgb(70, 75, 86)); pressed.setCornerRadius(dp(10));
        states.addState(new int[] {android.R.attr.state_pressed}, pressed);
        states.addState(new int[] {}, new android.graphics.drawable.ColorDrawable(Color.TRANSPARENT));
        b.setBackground(states);
        b.setTextSize(22); b.setTextColor(Color.WHITE);
        b.setPadding(0, 0, 0, 0);
        b.setMinimumWidth(0); b.setMinWidth(0);
    }
    void showCell(Button b, int v, int max, boolean heat, boolean now, String what) {
        String text = max == 1 ? (v == 1 ? "On" : "Off") : SEAT[v];
        int fill = v == 0 ? GRAPHITE : max == 1 ? HEAT : heat ? HEAT_LEVEL[v] : VENT_LEVEL[v];
        int edge = now ? NOW : v == 0 ? Color.rgb(114, 122, 138) : heat ? Color.rgb(228, 107, 104) : Color.rgb(97, 148, 247);
        android.graphics.drawable.StateListDrawable states = new android.graphics.drawable.StateListDrawable();
        int pressed = Color.rgb(Math.min(255, Color.red(fill) + 24), Math.min(255, Color.green(fill) + 24), Math.min(255, Color.blue(fill) + 24));
        states.addState(new int[] {android.R.attr.state_pressed}, buttonFace(pressed, edge, now ? 2 : 1));
        states.addState(new int[] {}, buttonFace(fill, edge, now ? 2 : 1));
        b.setBackground(states);
        b.setText(text);
        b.setTextSize(16);
        b.setAllCaps(false);
        b.setTypeface(v > 0 ? android.graphics.Typeface.DEFAULT_BOLD : android.graphics.Typeface.DEFAULT);
        b.setTextColor(v > 0 ? Color.WHITE : Color.rgb(191, 197, 208));
        b.setContentDescription(what + ": " + text + (now ? ", the step the last start used" : "") + ". Tap to change.");
    }
    void showHead(LinearLayout cell, TextView name, TextView temp, Button minus, Button plus,
                  String step, int f, boolean now, boolean heat) {
        android.graphics.drawable.GradientDrawable bg = new android.graphics.drawable.GradientDrawable();
        bg.setColor(GRAPHITE); bg.setCornerRadius(dp(12));
        bg.setStroke(dp(now ? 2 : 1), now ? NOW : Color.rgb(88, 93, 104));
        cell.setBackground(bg);
        name.setText(step.toUpperCase() + (now ? " · NOW" : ""));
        name.setTextColor(now ? NOW : Color.rgb(191, 197, 208));
        int shown = limit(f, heat);
        temp.setText(shown + unit());
        String side = heat ? "Heating " : "Ventilation ";
        minus.setContentDescription(side + step + " step temperature " + shown + " " + unit() + ": lower");
        plus.setContentDescription(side + step + " step temperature " + shown + " " + unit() + ": raise");
    }
    void showMode(Button one, Button steps, boolean useSteps, String side) {
        styleButton(one, useSteps ? GRAPHITE : OFF_SEL);
        styleButton(steps, useSteps ? OFF_SEL : GRAPHITE);
        one.setTypeface(useSteps ? android.graphics.Typeface.DEFAULT : android.graphics.Typeface.DEFAULT_BOLD);
        steps.setTypeface(useSteps ? android.graphics.Typeface.DEFAULT_BOLD : android.graphics.Typeface.DEFAULT);
        one.setPadding(dp(4), 0, dp(4), 0); steps.setPadding(dp(4), 0, dp(4), 0);
        one.setSelected(!useSteps); steps.setSelected(useSteps);
        one.setContentDescription(side + ": One level" + (useSteps ? "" : ", selected"));
        steps.setContentDescription(side + ": Temperature steps" + (useSteps ? ", selected" : ""));
    }

    LinearLayout settingRow(String name, String description, Button option) {
        LinearLayout row = new LinearLayout(this); row.setGravity(Gravity.CENTER_VERTICAL);
        LinearLayout labels = column(0); labels.setPadding(0, 0, dp(12), 0);
        TextView label = new TextView(this); label.setText(name); label.setTextColor(TEXT); label.setTextSize(16);
        labels.addView(label);
        TextView detail = hint(description); detail.setPadding(0, 0, 0, 0); labels.addView(detail);
        row.addView(labels, new LinearLayout.LayoutParams(0, -2, 1));
        row.addView(option, new LinearLayout.LayoutParams(dp(96), dp(ROW)));
        return row;
    }
    void updateThr() {
        if (thrLabel != null) thrLabel.setText("Below " + limit(thresholdF, true) + " " + unit());
        if (coolLabel != null) coolLabel.setText("Above " + limit(coolAboveF, false) + " " + unit());
        if (heatBar != null) showSlider(heatBar, thresholdF, 80, true);
        if (ventBar != null) showSlider(ventBar, coolAboveF, 120, false);
    }
    void showChoice(Button[] row, int selected, int color, String what) {
        for (int i = 0; i < row.length; i++) {
            boolean on = i == selected;
            styleButton(row[i], on ? (i == 0 ? OFF_SEL : color) : GRAPHITE);
            row[i].setTypeface(on ? android.graphics.Typeface.DEFAULT_BOLD : android.graphics.Typeface.DEFAULT);
            row[i].setTextSize(16);
            row[i].setSelected(on);
            row[i].setContentDescription(what + ": " + row[i].getText() + (on ? ", selected" : ""));
        }
    }
    void toggleButton(Button button, String label, boolean on, int color) {
        button.setText(on ? "On" : "Off");
        button.setContentDescription(label + ": " + (on ? "On" : "Off"));
        styleButton(button, on ? color : GRAPHITE);
    }
    void refresh() {
        showChoice(drvHeatSeg, seatDrv, HEAT, "Driver heating");
        showChoice(passHeatSeg, seatPass, HEAT, "Passenger heating");
        showChoice(wheelSeg, wheel ? 1 : 0, HEAT, "Steering-wheel heating");
        showChoice(drvVentSeg, ventDrv, BLUE, "Driver ventilation");
        showChoice(passVentSeg, ventPass, BLUE, "Passenger ventilation");
        showChoice(coolSeg, coolEnabled ? 1 : 0, BLUE, "Automatic ventilation");
        toggleButton(enBtn, "Automatic on every start", enabled, BLUE);
        toggleButton(diagBtn, "Diagnostic logging", diag, BLUE);
        passBtn.setText(passBuckled ? "Buckled" : "Always");
        passBtn.setContentDescription("Passenger seat on automatic: " + (passBuckled ? "When buckled in" : "Always"));
        styleButton(passBtn, passBuckled ? BLUE : GRAPHITE);
        boolean carKnown = carUnit == 1 || carUnit == 2;
        unitRow.setVisibility(carKnown ? View.GONE : View.VISIBLE);
        unitBtn.setText(unit());
        unitBtn.setContentDescription("Temperature unit: " + unit() + ", tap to change");
        applyDrvHeat.setContentDescription(seatDrv == 0 ? "Turn driver seat Off" : "Apply driver heating");
        applyPassHeat.setContentDescription(seatPass == 0 ? "Turn passenger seat Off" : "Apply passenger heating");
        applyDrvVent.setContentDescription(ventDrv == 0 ? "Turn driver seat Off" : "Apply driver ventilation");
        applyPassVent.setContentDescription(ventPass == 0 ? "Turn passenger seat Off" : "Apply passenger ventilation");
        // 3.2.0: One level or Steps on each side, and the step grid.
        showMode(heatOneBtn, heatStepsBtn, heatSteps, "Heating");
        showMode(ventOneBtn, ventStepsBtn, ventSteps, "Ventilation");
        heatOneBody.setVisibility(heatSteps ? View.GONE : View.VISIBLE);
        heatStepsBody.setVisibility(heatSteps ? View.VISIBLE : View.GONE);
        ventOneBody.setVisibility(ventSteps ? View.GONE : View.VISIBLE);
        ventStepsBody.setVisibility(ventSteps ? View.VISIBLE : View.GONE);
        int hs = heatStepFor(lastTempF), vs = ventStepFor(lastTempF);
        for (int i = 0; i < 3; i++) {
            boolean hn = i == hs, vn = i == vs;
            showHead(heatHeads[i], heatHeadName[i], heatHeadTemp[i], heatMinus[i], heatPlus[i], HEAT_STEP[i], heatT[i], hn, true);
            showCell(heatDrvCells[i], heatDrv[i], 3, true, hn, "Heating " + HEAT_STEP[i] + " step, driver");
            showCell(heatPasCells[i], heatPas[i], 3, true, hn, "Heating " + HEAT_STEP[i] + " step, passenger");
            showCell(heatWhlCells[i], heatWhl[i], 1, true, hn, "Heating " + HEAT_STEP[i] + " step, steering wheel");
            showHead(ventHeads[i], ventHeadName[i], ventHeadTemp[i], ventMinus[i], ventPlus[i], VENT_STEP[i], ventT[i], vn, false);
            showCell(ventDrvCells[i], ventStepDrv[i], 3, false, vn, "Ventilation " + VENT_STEP[i] + " step, driver");
            showCell(ventPasCells[i], ventStepPas[i], 3, false, vn, "Ventilation " + VENT_STEP[i] + " step, passenger");
        }
        saveState.setText(loadError.length() > 0 ? "Settings not loaded" : dirty ? "Unsaved changes" : "All changes saved");
        saveState.setTextColor(dirty ? Color.rgb(255, 204, 128) : Color.rgb(191, 197, 208));
        updateThr();
    }

    // ---- config I/O via `nemesis root -c` -------------------------------
    String runRoot(String cmd) {
        StringBuilder out = new StringBuilder();
        try {
            SeatCommands.shortRequest(cmd);
            Process p = new ProcessBuilder(NEM, "root", "-c", cmd).redirectErrorStream(true).start();
            BufferedReader r = new BufferedReader(new InputStreamReader(p.getInputStream()));
            String line;
            while ((line = r.readLine()) != null) out.append(line).append("\n");
            if (p.waitFor() != 0) return "ERR " + out.toString();
        } catch (Exception e) {
            return "ERR " + e.getMessage();
        }
        return out.toString();
    }

    int storedInt(java.util.Map<String, String> values, String name, int fallback) {
        try { return Integer.parseInt(values.get(name)); }
        catch (Exception e) { return fallback; }
    }

    void loadConfig() {
        String result = runRootBounded(SeatCommands.read());
        if (result.startsWith("ERR") || !result.contains("CONFIG_READ")) {
            loadError = "Could not load saved settings: " + result + ". Reopen the app before saving.";
            return;
        }
        applyValues(parse(result));
    }

    // Settings from the helper's "read". Values a 3.1.3 install never wrote stay at the
    // starting values above, so switching a side to Steps starts from a sensible grid.
    void applyValues(java.util.Map<String, String> values) {
        coolEnabled = storedInt(values, "cool_enabled", 0) == 1;
        coolAboveF = clamp(storedInt(values, "cool_above_f", 75), 0, 120);
        ventDrv = clamp(storedInt(values, "vent_drv", 0), 0, 3);
        ventPass = clamp(storedInt(values, "vent_pass", 0), 0, 3);
        enabled = storedInt(values, "enabled", 1) == 1;
        thresholdF = clamp(storedInt(values, "threshold_f", 50), 0, 80);
        wheel = storedInt(values, "wheel", 1) == 1;
        seatDrv = clamp(storedInt(values, "seat_drv", 0), 0, 3);
        seatPass = clamp(storedInt(values, "seat_pass", 0), 0, 3);
        uiTempIsC = storedInt(values, "ui_temp_is_c", 0) == 1;
        diag = storedInt(values, "diag", 0) == 1;
        heatSteps = storedInt(values, "heat_mode", 0) == 1;
        ventSteps = storedInt(values, "vent_mode", 0) == 1;
        int[] ht = new int[3], vt = new int[3];
        for (int i = 0; i < 3; i++) {
            ht[i] = clamp(storedInt(values, "heat_t" + (i + 1), heatT[i]), 0, 80);
            vt[i] = clamp(storedInt(values, "vent_t" + (i + 1), ventT[i]), 0, 120);
            heatDrv[i] = clamp(storedInt(values, "heat_drv" + (i + 1), heatDrv[i]), 0, 3);
            heatPas[i] = clamp(storedInt(values, "heat_pas" + (i + 1), heatPas[i]), 0, 3);
            heatWhl[i] = clamp(storedInt(values, "heat_whl" + (i + 1), heatWhl[i]), 0, 1);
            ventStepDrv[i] = clamp(storedInt(values, "vent_drv" + (i + 1), ventStepDrv[i]), 0, 3);
            ventStepPas[i] = clamp(storedInt(values, "vent_pas" + (i + 1), ventStepPas[i]), 0, 3);
        }
        // Only take stored temperatures that are in order; otherwise keep the starting ones.
        if (ht[0] > ht[1] && ht[1] > ht[2]) System.arraycopy(ht, 0, heatT, 0, 3);
        if (vt[0] < vt[1] && vt[1] < vt[2]) System.arraycopy(vt, 0, ventT, 0, 3);
        passBuckled = storedInt(values, "pass_mode", 1) == 1;
        lastTempF = storedInt(values, "last_temp_f", NO_TEMP);
        carUnit = storedInt(values, "car_unit", 0);
    }

    void saveConfig() {
        if (loadError.length() > 0) {
            toast("Settings were not loaded. Reopen the app before saving.");
            return;
        }
        int heatStart = heatSteps ? heatT[0] : thresholdF;
        boolean ventOn = ventSteps || coolEnabled;
        int ventStart = ventSteps ? ventT[0] : coolAboveF;
        if (ventOn && ventStart <= heatStart) {
            toast("Ventilation must start above where heating starts (" + limit(heatStart, true) + " " + unit() + ")");
            return;
        }
        String request;
        try {
            request = SeatCommands.save(enabled, thresholdF, wheel, seatDrv, seatPass,
                    uiTempIsC, coolEnabled, coolAboveF, ventDrv, ventPass, diag,
                    heatSteps, heatT, heatDrv, heatPas, heatWhl, ventSteps, ventT, ventStepDrv, ventStepPas, passBuckled);
        } catch (IllegalArgumentException e) {
            toast("Not saved: " + e.getMessage());
            statusLabel.setText("Not saved: " + e.getMessage());
            return;
        }
        executeSeatAction("Settings save", request);
    }

    // UI level 1/2/3 (Low/Med/High) -> seat enum 6/7/8 ; else 2 (off)

    // 3.2.0: in Steps, Test now sends the step the last start used, or the coldest
    // (hottest) step when there is none, so every seat that can come on is tried.
    void testHeating() {
        if (heatSteps) {
            int s = heatStepFor(lastTempF); if (s < 0) s = 2;
            executeSeatAction("Heating test (" + HEAT_STEP[s] + " step)", SeatCommands.heating(heatWhl[s] == 1, heatDrv[s], heatPas[s]));
        } else executeSeatAction("Heating test", SeatCommands.heating(wheel, seatDrv, seatPass));
    }

    void testVentilation() {
        if (ventSteps) {
            int s = ventStepFor(lastTempF); if (s < 0) s = 2;
            executeSeatAction("Ventilation test (" + VENT_STEP[s] + " step)", SeatCommands.ventilation(ventStepDrv[s], ventStepPas[s]));
        } else executeSeatAction("Ventilation test", SeatCommands.ventilation(ventDrv, ventPass));
    }

    void applyHeat(boolean driver) {
        executeSeatAction(driver ? "Driver heating command" : "Passenger heating command",
                SeatCommands.singleHeat(driver, driver ? seatDrv : seatPass));
    }

    void applyVent(boolean driver) {
        executeSeatAction(driver ? "Driver seat command" : "Passenger seat command",
                SeatCommands.singleVent(driver, driver ? ventDrv : ventPass));
    }

    void allOff() {
        executeSeatAction("Turn off command", SeatCommands.off());
    }

    void executeSeatAction(final String name, String commands) {
        if (commands.length() == 0) {
            toast("Select at least one level above Off");
            return;
        }
        if (!commandBusy.compareAndSet(false, true)) {
            toast("A seat command is already running. Please wait.");
            return;
        }
        final String script = SeatCommands.shortRequest(commands);
        // 3.3.3: only the tapped button shows it is working; commandBusy still blocks a second send.
        final Button working = tapped;
        final CharSequence label = working == null ? null : working.getText();
        if (working != null) working.setText("Sending…");
        statusLabel.setText(name + " in progress...");
        new Thread(new Runnable() {
            public void run() {
                String response;
                try { response = runRootBounded(script); }
                catch (Exception e) { response = "ERR " + e.getMessage(); }
                final String result = response;
                commandBusy.set(false);
                runOnUiThread(new Runnable() {
                    public void run() {
                        if (working != null) working.setText(label);
                        if (result.startsWith("ERR") || !result.contains("COMMANDS_ACCEPTED")) {
                            statusLabel.setText(name + " was not confirmed. " + result
                                    + " Some commands may already have applied; check the factory controls.");
                            toast("Command not confirmed");
                        } else {
                            if (name.equals("Settings save")) {
                                dirty = false;
                                refresh();
                                statusLabel.setText("Settings saved. They run automatically on every start.");
                                toast("Settings saved");
                            } else {
                                statusLabel.setText(name + " sent. Check the seat page and the seats.");
                                toast("Command sent");
                            }
                        }
                    }
                });
            }
        }).start();
    }

    // KitKat-compatible timeout: no Process.waitFor(timeout) API required.
    String runRootBounded(String cmd) {
        Process started = null;
        try {
            SeatCommands.shortRequest(cmd);
            started = new ProcessBuilder(NEM, "root", "-c", cmd).redirectErrorStream(true).start();
            final Process process = started;
            final StringBuilder output = new StringBuilder();
            Thread drain = new Thread(new Runnable() {
                public void run() {
                    try {
                        BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()));
                        String line;
                        while ((line = reader.readLine()) != null) {
                            synchronized (output) {
                                if (output.length() < 16384) output.append(line).append("\n");
                            }
                        }
                        reader.close();
                    } catch (Exception ignored) { }
                }
            });
            drain.setDaemon(true);
            drain.start();
            long end = android.os.SystemClock.elapsedRealtime() + 10000;
            int exit;
            for (;;) {
                try { exit = process.exitValue(); break; }
                catch (IllegalThreadStateException running) {
                    if (android.os.SystemClock.elapsedRealtime() >= end) {
                        process.destroy();
                        return "ERR timed out; vehicle state is unknown. Use the factory controls. "
                                + "If commands remain locked, restart the head unit.";
                    }
                    Thread.sleep(50);
                }
            }
            drain.join(500);
            synchronized (output) {
                return exit == 0 ? output.toString() : "ERR " + output.toString();
            }
        } catch (Exception e) {
            if (started != null) started.destroy();
            return "ERR " + e.getMessage();
        }
    }

    // copy diag.log onto a plugged-in USB stick (for users without ADB)
    // 3.4.1: the button itself says when it is writing and when it is done. The
    // copy runs off the screen thread so that the "Writing" text can be drawn.
    Button copyBtn;
    boolean copying = false;
    void copyLogToUsb() {
        if (copying) return;
        copying = true;
        copyBtn.setText("Writing to USB… leave the stick in");
        statusLabel.setText("Copying diag.log to USB…");
        final String cmd = "L=" + STATE + "/diag.log; [ -f \"$L\" ] || { echo NOLOG; exit 0; }; "
            + "for u in /storage/usb0 /storage/usb1 /mnt/media_rw/usb0 /mnt/usbhost0; do "
            + "[ -d \"$u\" ] && cp \"$L\" \"$u/coldstart-diag.log\" 2>/dev/null && { sync; echo COPIED $u; break; }; done";
        new Thread(new Runnable() {
            public void run() {
                final String r = runRoot(cmd).trim();
                runOnUiThread(new Runnable() { public void run() { copyDone(r); }});
            }
        }).start();
    }
    void copyDone(String r) {
        copying = false;
        if (r.startsWith("COPIED")) {
            copyBtn.setText("Done. Copied to USB, you can remove the stick");
            toast("Log copied to USB");
            statusLabel.setText("diag.log copied to " + r.substring(6).trim() + " as coldstart-diag.log");
        } else if (r.startsWith("NOLOG")) {
            copyBtn.setText("No log yet. Nothing was copied");
            toast("No log yet");
            statusLabel.setText("No diag.log yet. Turn Diagnostic logging On, Save, then start the car once.");
        } else {
            copyBtn.setText("Not copied. Check the stick and tap again");
            toast("No USB found");
            statusLabel.setText("No USB stick detected. Insert a FAT32 stick and try again.");
        }
    }

    // ---- small view helpers --------------------------------------------
    int dp(int v) { return (int) (v * getResources().getDisplayMetrics().density); }
    int clamp(int v, int lo, int hi) { return v < lo ? lo : (v > hi ? hi : v); }
    void toast(String s) { Toast.makeText(this, s, Toast.LENGTH_SHORT).show(); }

    TextView hint(String s) {
        TextView t = new TextView(this);
        t.setText(s); t.setTextColor(Color.rgb(191, 197, 208)); t.setTextSize(13);
        t.setPadding(0, 0, 0, dp(12)); return t;
    }
    void styleButton(Button button, int color) {
        android.graphics.drawable.StateListDrawable states = new android.graphics.drawable.StateListDrawable();
        states.addState(new int[] {-android.R.attr.state_enabled}, buttonFace(Color.rgb(44, 44, 44), Color.rgb(70, 70, 70)));
        int edge = color == HEAT ? Color.rgb(228, 107, 104) : color == BLUE ? Color.rgb(97, 148, 247) : Color.rgb(114, 122, 138);
        int pressed = Color.rgb(Math.min(255, Color.red(color) + 24), Math.min(255, Color.green(color) + 24), Math.min(255, Color.blue(color) + 24));
        states.addState(new int[] {android.R.attr.state_pressed}, buttonFace(pressed, edge));
        states.addState(new int[] {android.R.attr.state_focused}, buttonFace(color, edge));
        states.addState(new int[] {}, buttonFace(color, edge));
        button.setBackground(states);
        button.setTextColor(Color.rgb(243, 241, 233));
        button.setTextSize(16);
        button.setAllCaps(false);
        button.setMinimumHeight(dp(48));
        button.setPadding(dp(12), dp(8), dp(12), dp(8));
    }
    android.graphics.drawable.GradientDrawable buttonFace(int color, int border) { return buttonFace(color, border, 1); }
    android.graphics.drawable.GradientDrawable buttonFace(int color, int border, int strokeDp) {
        int top = Color.rgb(Math.min(255, Color.red(color) + 14), Math.min(255, Color.green(color) + 14), Math.min(255, Color.blue(color) + 14));
        android.graphics.drawable.GradientDrawable face = new android.graphics.drawable.GradientDrawable(
                android.graphics.drawable.GradientDrawable.Orientation.TOP_BOTTOM, new int[] {top, color});
        face.setCornerRadius(dp(12));
        face.setStroke(dp(strokeDp), border);
        return face;
    }
    // 3.1.2: the slider draws its own line and handle. The car's built-in slider look
    // drew the handle above the line; this line is always drawn through the middle of
    // the slider's inner space, and that space is exactly one handle tall.
    static class Line extends android.graphics.drawable.Drawable {
        final android.graphics.Paint paint = new android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG);
        final float thick;
        Line(int color, float thick) { paint.setColor(color); this.thick = thick; }
        @Override public void draw(android.graphics.Canvas c) {
            android.graphics.Rect b = getBounds();
            float mid = b.exactCenterY();
            c.drawRoundRect(new android.graphics.RectF(b.left, mid - thick / 2, b.right, mid + thick / 2), thick / 2, thick / 2, paint);
        }
        @Override public void setAlpha(int a) { paint.setAlpha(a); }
        @Override public void setColorFilter(android.graphics.ColorFilter f) { paint.setColorFilter(f); }
        @Override public int getOpacity() { return android.graphics.PixelFormat.TRANSLUCENT; }
    }
    static final int THUMB = 28;   // dp
    void tintSlider(SeekBar slider, int color) {
        android.graphics.drawable.Drawable track = new Line(Color.rgb(70, 75, 86), dp(4));
        android.graphics.drawable.Drawable fill = new android.graphics.drawable.ClipDrawable(
                new Line(color, dp(4)), Gravity.LEFT, android.graphics.drawable.ClipDrawable.HORIZONTAL);
        android.graphics.drawable.LayerDrawable bar = new android.graphics.drawable.LayerDrawable(
                new android.graphics.drawable.Drawable[] {track, fill});
        bar.setId(0, android.R.id.background);
        bar.setId(1, android.R.id.progress);
        android.graphics.drawable.GradientDrawable knob = new android.graphics.drawable.GradientDrawable();
        knob.setShape(android.graphics.drawable.GradientDrawable.OVAL);
        knob.setColor(Color.rgb(210, 225, 255));
        knob.setStroke(dp(3), color);
        knob.setSize(dp(THUMB), dp(THUMB));
        int p = slider.getProgress();
        slider.setProgressDrawable(bar);
        slider.setThumb(knob);
        slider.setThumbOffset(dp(THUMB) / 2);
        // Android 4.4 draws the handle at the top of the slider's inner space, not the
        // middle. Making that space exactly one handle tall puts the handle on the line.
        int v = (dp(SLIDER) - dp(THUMB)) / 2;
        slider.setPadding(dp(THUMB) / 2 + dp(2), v, dp(THUMB) / 2 + dp(2), dp(SLIDER) - dp(THUMB) - v);
        slider.setProgress(0); slider.setProgress(p);   // redraw the fill at the saved value
    }
    // A plain View with WRAP_CONTENT may measure to all remaining height on KitKat.
    // Fixed-height spacers keep tabs and content inside the panel.
    View gap() { return gap(10); }
    View gap(int size) {
        View spacer = new View(this);
        spacer.setLayoutParams(new LinearLayout.LayoutParams(-1, dp(size)));
        return spacer;
    }
}
