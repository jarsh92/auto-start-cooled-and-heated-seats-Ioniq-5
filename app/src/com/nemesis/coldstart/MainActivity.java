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
 */
public class MainActivity extends Activity {

    static final String STATE = "/data/nemesis/state/coldstart.heat";
    static final String NEM = "/system/xbin/nemesis";
    static final String[] SEAT = { "Off", "Low", "Med", "High" };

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

    TextView thrLabel, coolLabel, statusLabel, saveState;
    Button saveBtn, gearBtn, enBtn, unitBtn, diagBtn;
    Button heatTestBtn, ventTestBtn, applyDrvVent, applyPassVent, applyDrvHeat, applyPassHeat;
    Button[] drvHeatSeg, passHeatSeg, drvVentSeg, passVentSeg, wheelSeg, coolSeg;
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
    SeekBar heatBar, ventBar;
    SeekBar heatSlider() { return heatBar; }
    SeekBar ventSlider() { return ventBar; }
    static final int SLIDER = 48; // dp; tall enough for the whole thumb on the car
    static final int ROW = 48;   // dp; every touch target is at least 48 dp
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

        // Header: icon, name + save state, Save, gear, Close.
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
        saveState = hint("");
        saveState.setPadding(0, 0, 0, 0);
        brand.addView(saveState);
        heading.addView(brand, new LinearLayout.LayoutParams(0, -2, 1));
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
        thrLabel = new TextView(this);
        SeekBar cold = heatBar = slider(80, thresholdF, HEAT, "Heating threshold in Fahrenheit", new Slide() {
            public void moved(int value) { thresholdF = value; changed(); }
        });
        heat.addView(columnTitle("Heating", Color.rgb(255, 138, 128), cold, thrLabel));
        drvHeatSeg = levels(new Pick() { public void picked(int v) { seatDrv = v; changed(); }});
        applyDrvHeat = command("Apply", new Runnable() { public void run() { applyHeat(true); }});
        heat.addView(seatRow("Driver", drvHeatSeg, applyDrvHeat));
        passHeatSeg = levels(new Pick() { public void picked(int v) { seatPass = v; changed(); }});
        applyPassHeat = command("Apply", new Runnable() { public void run() { applyHeat(false); }});
        heat.addView(seatRow("Passenger", passHeatSeg, applyPassHeat));
        wheelSeg = onOff(new Pick() { public void picked(int v) { wheel = v == 1; changed(); }});
        heatTestBtn = command("Test heating now", new Runnable() { public void run() { testHeating(); }});
        styleButton(heatTestBtn, HEAT);
        heat.addView(seatRow("Wheel", wheelSeg, null, heatTestBtn));

        LinearLayout vent = panel();
        coolLabel = new TextView(this);
        SeekBar warm = ventBar = slider(120, coolAboveF, BLUE, "Ventilation threshold in Fahrenheit", new Slide() {
            public void moved(int value) { coolAboveF = value; changed(); }
        });
        vent.addView(columnTitle("Ventilation", Color.rgb(138, 176, 255), warm, coolLabel));
        drvVentSeg = levels(new Pick() { public void picked(int v) { ventDrv = v; changed(); }});
        applyDrvVent = command("Apply", new Runnable() { public void run() { applyVent(true); }});
        vent.addView(seatRow("Driver", drvVentSeg, applyDrvVent));
        passVentSeg = levels(new Pick() { public void picked(int v) { ventPass = v; changed(); }});
        applyPassVent = command("Apply", new Runnable() { public void run() { applyVent(false); }});
        vent.addView(seatRow("Passenger", passVentSeg, applyPassVent));
        coolSeg = onOff(new Pick() { public void picked(int v) { coolEnabled = v == 1; changed(); }});
        ventTestBtn = command("Test ventilation now", new Runnable() { public void run() { testVentilation(); }});
        styleButton(ventTestBtn, BLUE);
        vent.addView(seatRow("Automatic", coolSeg, null, ventTestBtn));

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
        unitBtn = control("", new Runnable() { public void run() { uiTempIsC = !uiTempIsC; changed(); }});
        settingsPage.addView(settingRow("Dashboard temperature unit", "Only used when the car's log does not say °F or °C", unitBtn), new LinearLayout.LayoutParams(-1, dp(52)));
        diagBtn = control("", new Runnable() { public void run() { diag = !diag; changed(); }});
        settingsPage.addView(settingRow("Diagnostic logging", "Record startup and command details", diagBtn), new LinearLayout.LayoutParams(-1, dp(52)));
        settingsPage.addView(control("Copy diagnostic log to USB", new Runnable() { public void run() { copyLogToUsb(); }}),
                testParams());

        bodyScroll = new ScrollView(this);
        bodyScroll.setFillViewport(false);
        LinearLayout content = column(0);
        content.addView(mainPage, new LinearLayout.LayoutParams(-1, -2));
        content.addView(settingsPage, new LinearLayout.LayoutParams(-1, -2));
        settingsPage.setVisibility(View.GONE);
        bodyScroll.addView(content, new ScrollView.LayoutParams(-1, -2));
        frame.addView(bodyScroll, new LinearLayout.LayoutParams(-1, 0, 1));

        // Footer: All Off and the status line.
        frame.addView(gap(8));
        LinearLayout footer = new LinearLayout(this);
        footer.setGravity(Gravity.CENTER_VERTICAL);
        Button allOff = command("All Off · Both seats + steering wheel", new Runnable() { public void run() { allOff(); }});
        footer.addView(allOff, sized(360, 0, 12));
        statusLabel = hint("Saved settings run automatically on every start.");
        statusLabel.setPadding(0, 0, 0, 0);
        statusLabel.setMaxLines(2);
        statusLabel.setEllipsize(android.text.TextUtils.TruncateAt.END);
        footer.addView(statusLabel, new LinearLayout.LayoutParams(0, -2, 1));
        frame.addView(footer, new LinearLayout.LayoutParams(-1, dp(ROW)));

        FrameLayout backdrop = new FrameLayout(this);
        backdrop.setBackgroundColor(Color.rgb(9, 11, 15));
        backdrop.setPadding(dp(12), dp(8), dp(12), dp(8));
        int available = getResources().getDisplayMetrics().widthPixels - dp(24);
        backdrop.addView(frame, new FrameLayout.LayoutParams(Math.min(dp(1320), available), -1, Gravity.CENTER));
        setContentView(backdrop);
        dirty = false;
        refresh();
        if (loadError.length() > 0) statusLabel.setText(loadError);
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
        Button b = control(text, action); commandButtons.add(b); return b;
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
    // Title, slider and threshold share one row (3.1.1: frees room on the car's shorter screen).
    LinearLayout columnTitle(String name, int color, SeekBar slider, TextView value) {
        LinearLayout row = new LinearLayout(this);
        row.setGravity(Gravity.CENTER_VERTICAL);
        TextView t = new TextView(this);
        t.setText(name); t.setTextColor(color); t.setTextSize(19);
        t.setTypeface(android.graphics.Typeface.DEFAULT_BOLD);
        row.addView(t, new LinearLayout.LayoutParams(dp(124), -2));
        row.addView(slider, new LinearLayout.LayoutParams(0, dp(SLIDER), 1));
        value.setTextColor(TEXT); value.setTextSize(16);
        value.setPadding(dp(8), 0, 0, 0);
        row.addView(value, new LinearLayout.LayoutParams(-2, -2));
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
    LinearLayout seatRow(String label, Button[] choices, Button apply) { return seatRow(label, choices, apply, null); }
    LinearLayout seatRow(String label, Button[] choices, Button apply, Button extra) {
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
        if (choices.length == 2) {        // keep On/Off the same width as two level buttons
            if (extra != null) {          // 3.1.1: Test sits beside On/Off instead of its own row
                LinearLayout.LayoutParams ep = new LinearLayout.LayoutParams(0, dp(ROW), 2);
                ep.setMargins(dp(3), 0, dp(3), 0);
                extra.setPadding(dp(4), 0, dp(4), 0);
                row.addView(extra, ep);
            } else row.addView(new View(this), new LinearLayout.LayoutParams(0, dp(ROW), 2));
        }
        LinearLayout.LayoutParams ap = new LinearLayout.LayoutParams(dp(84), dp(ROW));
        ap.setMargins(dp(5), 0, 0, 0);
        if (apply != null) { apply.setPadding(dp(4), 0, dp(4), 0); row.addView(apply, ap); }
        else row.addView(new View(this), ap);
        LinearLayout wrap = column(0);
        wrap.addView(row, new LinearLayout.LayoutParams(-1, dp(ROW + 6)));
        return wrap;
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
        if (thrLabel != null) thrLabel.setText("Below " + thresholdF + " °F · " + Math.round((thresholdF - 32) * 5f / 9f) + " °C");
        if (coolLabel != null) coolLabel.setText("Above " + coolAboveF + " °F · " + Math.round((coolAboveF - 32) * 5f / 9f) + " °C");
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
        unitBtn.setText(uiTempIsC ? "°C" : "°F");
        unitBtn.setContentDescription("Dashboard temperature unit: " + (uiTempIsC ? "°C" : "°F"));
        applyDrvHeat.setContentDescription(seatDrv == 0 ? "Turn driver seat Off" : "Apply driver heating");
        applyPassHeat.setContentDescription(seatPass == 0 ? "Turn passenger seat Off" : "Apply passenger heating");
        applyDrvVent.setContentDescription(ventDrv == 0 ? "Turn driver seat Off" : "Apply driver ventilation");
        applyPassVent.setContentDescription(ventPass == 0 ? "Turn passenger seat Off" : "Apply passenger ventilation");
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
        java.util.Map<String, String> values = new java.util.HashMap<String, String>();
        for (String line : result.split("\n")) {
            int equal = line.indexOf('=');
            if (equal > 0) values.put(line.substring(0, equal), line.substring(equal + 1).trim());
        }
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
    }

    void saveConfig() {
        if (loadError.length() > 0) {
            toast("Settings were not loaded. Reopen the app before saving.");
            return;
        }
        if (coolEnabled && coolAboveF <= thresholdF) {
            toast("Ventilation threshold must be higher than heating threshold");
            return;
        }
        executeSeatAction("Settings save", SeatCommands.save(enabled, thresholdF, wheel, seatDrv, seatPass,
                uiTempIsC, coolEnabled, coolAboveF, ventDrv, ventPass, diag));
    }

    // UI level 1/2/3 (Low/Med/High) -> seat enum 6/7/8 ; else 2 (off)

    void testHeating() {
        executeSeatAction("Heating test", SeatCommands.heating(wheel, seatDrv, seatPass));
    }

    void testVentilation() {
        executeSeatAction("Ventilation test", SeatCommands.ventilation(ventDrv, ventPass));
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
        for (Button button : commandButtons) button.setEnabled(false);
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
                        for (Button button : commandButtons) button.setEnabled(true);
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
                                statusLabel.setText(name + " sent. Check the factory indicators and seat response.");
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
    void copyLogToUsb() {
        String cmd = "L=" + STATE + "/diag.log; [ -f \"$L\" ] || { echo NOLOG; exit 0; }; "
            + "for u in /storage/usb0 /storage/usb1 /mnt/media_rw/usb0 /mnt/usbhost0; do "
            + "[ -d \"$u\" ] && cp \"$L\" \"$u/coldstart-diag.log\" 2>/dev/null && { echo COPIED $u; break; }; done";
        String r = runRoot(cmd).trim();
        if (r.startsWith("COPIED")) {
            toast("Log copied to USB");
            statusLabel.setText("diag.log copied to " + r.substring(6).trim() + " as coldstart-diag.log");
        } else if (r.startsWith("NOLOG")) {
            toast("No log yet");
            statusLabel.setText("No diag.log yet. Turn Diagnostic logging On, Save, then start the car once.");
        } else {
            toast("No USB found");
            statusLabel.setText("No USB stick detected. Insert a FAT32 stick and try again.");
        }
    }

    // ---- small view helpers --------------------------------------------
    int dp(int v) { return (int) (v * getResources().getDisplayMetrics().density); }
    int clamp(int v, int lo, int hi) { return v < lo ? lo : (v > hi ? hi : v); }
    void toast(String s) { Toast.makeText(this, s, Toast.LENGTH_SHORT).show(); }

    TextView title(String s) {
        TextView t = new TextView(this);
        t.setText(s); t.setTextColor(Color.WHITE); t.setTextSize(26);
        t.setPadding(0, 0, 0, dp(8)); return t;
    }
    TextView section(String s) {
        TextView t = new TextView(this);
        t.setText(s); t.setTextColor(Color.rgb(100, 153, 255)); t.setTextSize(16);
        t.setPadding(0, dp(8), 0, dp(4)); return t;
    }
    TextView hint(String s) {
        TextView t = new TextView(this);
        t.setText(s); t.setTextColor(Color.rgb(191, 197, 208)); t.setTextSize(13);
        t.setPadding(0, 0, 0, dp(12)); return t;
    }
    LinearLayout page() {
        LinearLayout panel = new LinearLayout(this);
        panel.setOrientation(LinearLayout.VERTICAL);
        panel.setPadding(dp(16), dp(8), dp(16), dp(8));
        panel.setBackgroundColor(Color.TRANSPARENT);
        return panel;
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
    android.graphics.drawable.GradientDrawable buttonFace(int color, int border) {
        int top = Color.rgb(Math.min(255, Color.red(color) + 14), Math.min(255, Color.green(color) + 14), Math.min(255, Color.blue(color) + 14));
        android.graphics.drawable.GradientDrawable face = new android.graphics.drawable.GradientDrawable(
                android.graphics.drawable.GradientDrawable.Orientation.TOP_BOTTOM, new int[] {top, color});
        face.setCornerRadius(dp(12));
        face.setStroke(dp(1), border);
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
