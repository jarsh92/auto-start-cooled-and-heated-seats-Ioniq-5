package com.nemesis.coldstart;

/** Only short, validated requests cross the NEMESIS root IPC channel. */
final class SeatCommands {
    static final String HELPER = "/system/bin/sh /data/nemesis/apps/coldstart.heat/scripts/seat-action.sh";
    private SeatCommands() {}
    static int level(int value) {
        if (value < 0 || value > 3) throw new IllegalArgumentException("Seat level must be 0..3");
        return value;
    }
    static String shortRequest(String request) {
        // Actual receiver rejects >=768 bytes. Keep generous headroom.
        try {
            if (request.getBytes("UTF-8").length > 512) throw new IllegalArgumentException("NEMESIS request too long");
        } catch (java.io.UnsupportedEncodingException e) { throw new IllegalStateException(e); }
        return request;
    }
    static String heating(boolean wheel, int driver, int passenger) {
        level(driver); level(passenger);
        if (!wheel && driver == 0 && passenger == 0) return "";
        return shortRequest(HELPER + " heat " + (wheel ? 1 : 0) + " " + driver + " " + passenger);
    }
    static String ventilation(int driver, int passenger) {
        level(driver); level(passenger);
        if (driver == 0 && passenger == 0) return "";
        return shortRequest(HELPER + " vent " + driver + " " + passenger);
    }
    static String singleHeat(boolean driver, int value) {
        level(value);
        return shortRequest(HELPER + (driver ? " driver_heat " : " passenger_heat ") + value);
    }
    static String singleVent(boolean driver, int value) {
        level(value);
        return shortRequest(HELPER + (driver ? " driver " : " passenger ") + value);
    }
    static String off() { return shortRequest(HELPER + " off"); }
    static String read() { return shortRequest(HELPER + " read"); }
    static String save(boolean enabled, int threshold, boolean wheel, int driver, int passenger,
            boolean celsius, boolean cooling, int above, int ventDriver, int ventPassenger, boolean diag) {
        if (cooling && above <= threshold) throw new IllegalArgumentException("Invalid temperature thresholds");
        return shortRequest(baseArgs(enabled, threshold, wheel, driver, passenger, celsius, cooling, above,
                ventDriver, ventPassenger, diag));
    }
    // The 11 one-level values. Whether heating and ventilation overlap depends on the
    // mode of each side, so the callers check that.
    private static String baseArgs(boolean enabled, int threshold, boolean wheel, int driver, int passenger,
            boolean celsius, boolean cooling, int above, int ventDriver, int ventPassenger, boolean diag) {
        level(driver); level(passenger); level(ventDriver); level(ventPassenger);
        if (threshold < 0 || threshold > 80 || above < 0 || above > 120)
            throw new IllegalArgumentException("Invalid temperature thresholds");
        return HELPER + " save " + (enabled ? 1 : 0) + " " + threshold + " " + (wheel ? 1 : 0)
                + " " + driver + " " + passenger + " " + (celsius ? 1 : 0) + " " + (cooling ? 1 : 0)
                + " " + above + " " + ventDriver + " " + ventPassenger + " " + (diag ? 1 : 0);
    }
    /** 3.2.0 (written with Claude): the 11 one-level values plus the temperature steps,
     *  in the order seat-action.sh expects (34 values). */
    static String save(boolean enabled, int threshold, boolean wheel, int driver, int passenger,
            boolean celsius, boolean cooling, int above, int ventDriver, int ventPassenger, boolean diag,
            boolean heatSteps, int[] heatT, int[] heatDrv, int[] heatPas, int[] heatWhl,
            boolean ventSteps, int[] ventT, int[] ventDrv, int[] ventPas, boolean passBuckled) {
        String base = baseArgs(enabled, threshold, wheel, driver, passenger, celsius, cooling, above,
                ventDriver, ventPassenger, diag);
        if (!(heatT[0] > heatT[1] && heatT[1] > heatT[2] && heatT[2] >= 0 && heatT[0] <= 80))
            throw new IllegalArgumentException("Heating steps must get colder from left to right");
        if (!(ventT[0] < ventT[1] && ventT[1] < ventT[2] && ventT[0] >= 0 && ventT[2] <= 120))
            throw new IllegalArgumentException("Ventilation steps must get hotter from left to right");
        int heatStart = heatSteps ? heatT[0] : threshold;
        boolean ventOn = ventSteps || cooling;
        int ventStart = ventSteps ? ventT[0] : above;
        if (ventOn && ventStart <= heatStart) throw new IllegalArgumentException("Invalid temperature thresholds");
        StringBuilder s = new StringBuilder(base);
        s.append(heatSteps ? " 1" : " 0");
        for (int v : heatT) s.append(' ').append(v);
        for (int v : heatDrv) s.append(' ').append(level(v));
        for (int v : heatPas) s.append(' ').append(level(v));
        for (int v : heatWhl) { if (v != 0 && v != 1) throw new IllegalArgumentException("Wheel must be 0 or 1"); s.append(' ').append(v); }
        s.append(ventSteps ? " 1" : " 0");
        for (int v : ventT) s.append(' ').append(v);
        for (int v : ventDrv) s.append(' ').append(level(v));
        for (int v : ventPas) s.append(' ').append(level(v));
        s.append(passBuckled ? " 1" : " 0");   // 3.3.3
        return shortRequest(s.toString());
    }
}
