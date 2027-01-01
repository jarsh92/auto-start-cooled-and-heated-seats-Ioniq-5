#!/system/bin/sh
# Auto Seat 3.4.1 - autoseat.heat/apply
# 3.4.1 (Dec 2026, written with Claude): remembers which unit the car shows
# outside temperature in (tempunit 1 = C, 2 = F) so the app can show the same.
# Settings and temperature decisions stay in F.
# 3.3.4 (Dec 2026, written with Claude): a passenger button choice is kept when a
# driver button follows; nothing is sent after the car is turned off; a command
# lock left by a stopped service is cleared; a passenger-seat change made by hand
# right after automatic heat is respected.
# 3.3.3 (Dec 2026, written with Claude): starts, temperatures and seat samples
# no longer depend on log dates, so an old boot clock cannot break a drive.
# 3.3.2 (Dec 2026, written with Claude): passenger detection. With pass_mode=1
# (the default) the passenger seat is only turned on while the car reports
# someone on it AND their belt buckled, for the whole drive, with no timer.
# Signals confirmed on Josh's car 2026-12-21 in the TAS_HS status line:
# OccupancyPa 1 = occupied, SeatBeltPs 0 = buckled. pass_mode=0 is 3.2.0.
# 3.2.0 (Dec 2026, written with Claude): optional temperature steps. Each side
# (heating, ventilation) is "One level" (exactly as 3.1.3) or "Steps": three
# temperatures, each with its own driver, passenger (and wheel) level. Nothing
# changes until the driver picks Steps in the app and saves.
# Written with Claude for Josh Waldmire's US 2023 Ioniq 5 Limited (Gen5W, build
# eng.vmadmin.20260903.161833). Builds on Auto Seat 2.0 (ChatGPT/Codex) and
# Gregory Taylor's Cold-start Heat. No independent human code review.
#
# What changed from 2.0: 2.0 decided once per head-unit boot, so it missed every
# start after the first while Android stayed up. 3.0 stays running and makes one
# decision for every real ignition ON, even when the head unit never rebooted.
#
# A "real start" is the head unit's own ivi_welcome_ign_on event changing to 1.
# Opening a door, waking the screen or the head unit booting on its own does not
# set it (seen on the car 2026-11-28: boot at 23:31 in shutdown-delay mode with no
# ignition; door 23:34:27; ignition ON 23:34:37; outside temp logged 23:34:37.9).
#
# The seat and wheel commands, values, settings files, manual-priority marker and
# command lock are exactly the ones Auto Seat 2.0 used and that were tested on
# this car. No new commands are sent.
#   wheel:      service call com.hkmc.vr 16 i32 1
#   drv seat:   service call com.hkmc.micom.usm 213 i32 <v>
#   pass seat:  service call com.hkmc.micom.usm 214 i32 <v>
#   heat 6/7/8 = low/med/high, vent 3/4/5 = low/med/high, 2 = off
#
# Only mksh built-ins plus toolbox tools that Auto Seat 2.0 already used on this
# car: logcat, grep, service, date, sleep, cat, mkdir, rmdir, rm, mv, cp, sync.
# No printf, tail, wc, awk or busybox.
export PATH=/data/nemesis/bin:/sbin:/vendor/bin:/system/sbin:/system/bin:/system/xbin
export LD_LIBRARY_PATH=/vendor/lib:/system/lib

TAG=coldstart.heat
STATE=/data/nemesis/state/$TAG
RUN=/dev/seat-comfort          # cleared on every head-unit reboot (tmpfs)
LOG=$STATE/decisions.log
DIAG=$STATE/diag.log
umask 077
mkdir -p "$STATE" "$RUN" || exit 1

# Keep this boot's decisions plus the previous boot's.
if [ ! -f "$RUN/service.started" ] && [ -f "$LOG" ]; then
    mv "$LOG" "$STATE/decisions.previous.log"
fi
: > "$RUN/service.started"

log() {
    _now=$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)
    read -r _up _ < /proc/uptime 2>/dev/null || _up=?
    echo "$_now up=$_up $*" >> "$LOG"
    [ "$(cfg diag 0)" = 1 ] && echo "$_now up=$_up $*" >> "$DIAG"
    echo "autoseat: $*"
}

cfg() { _f="$STATE/$1"; _d="$2"; if [ -r "$_f" ]; then read -r _v < "$_f" 2>/dev/null; case "$_v" in ''|*[!0-9-]*) echo "$_d";; *) echo "$_v";; esac; else echo "$_d"; fi; }
# 3.2.0 temperature steps. Defaults match the app's starting values; nothing uses
# them until the driver switches a side to Steps in the app and saves.
sdef() {
    case "$1" in
        heat_t1) echo 50;; heat_t2) echo 38;; heat_t3) echo 25;;
        heat_drv1) echo 1;; heat_drv2) echo 2;; heat_drv3) echo 3;;
        heat_pas1) echo 0;; heat_pas2) echo 1;; heat_pas3) echo 2;;
        heat_whl1) echo 0;; heat_whl2) echo 1;; heat_whl3) echo 1;;
        vent_t1) echo 75;; vent_t2) echo 85;; vent_t3) echo 95;;
        vent_drv1) echo 1;; vent_drv2) echo 2;; vent_drv3) echo 3;;
        vent_pas1) echo 0;; vent_pas2) echo 0;; vent_pas3) echo 1;;
        *) echo 0;;
    esac
}
scfg() { cfg "$1" "$(sdef "$1")"; }
seat_enum() { case "$1" in 1) echo 6;; 2) echo 7;; 3) echo 8;; *) echo 2;; esac; }
vent_enum() { case "$1" in 1) echo 3;; 2) echo 4;; 3) echo 5;; *) echo 2;; esac; }

# Logcat time stamps look like "11-28 23:34:37.130": no year. The head-unit clock
# starts at a placeholder date (01-01 2015, but 10-31 and 11-01 2000 were also
# seen on the car) and jumps to the real time seconds later, so comparing stamps
# can put a new line "before" the start. 3.3.3 therefore goes by log order: a
# line is new if it was not already the newest one when the start was handled.
newer() {   # is $1 strictly later than $2 ?
    [ -z "$2" ] && return 0
    case "$2" in 12-*) case "$1" in 01-*) return 0;; esac;; esac
    [[ "$1" > "$2" ]]
}
stamp() { echo "${1%% [IDVWEF]/*}"; }
# Was line $1 logged for the start stamped $2? $3 = newest such line at that
# moment. The stamp test still catches a line that arrived just before $3 was read.
after_start() { [ "$1" != "$3" ] || newer "$(stamp "$1")" "$2"; }

# Newest line in the main/system log that contains $1 (no tail on this unit).
last_match() { _h=$(logcat -d -v time 2>/dev/null | grep "$1"); _l=""; while IFS= read -r _x; do [ -n "$_x" ] && _l=$_x; done <<EOF
$_h
EOF
echo "$_l"; }

# Outside temperature in F from a line logged after the start ($1), or empty.
# Same parsing and sanity limits as 2.0, including the -1 / tempunit<=0 sentinel.
# 3.0.1: -40 is also a "not ready" value. On 2026-11-29 the car logged -40
# (tempunit 3, then tempunit 2) for about 1.7 s after the 16:22 and 18:48 starts,
# before the real 52F / 44F. -40 reads the same in F and C, so it is rejected in
# both; the loop waits for the next reading.
fresh_temp() {
    TEMP_F=""; TEMP_SRC=""
    _line=$(last_match '"outTemperature":')
    case "$_line" in *'"outTemperature":'*)
        if after_start "$_line" "$1" "$OLD_ECO"; then
            _c=${_line#*\"outTemperature\":}; _c=${_c%%[!0-9-]*}
            case "$_c" in ''|*[!0-9-]*|-40) ;; *)
                if [ "$_c" -ge -50 ] && [ "$_c" -le 60 ]; then TEMP_F=$(( _c * 9 / 5 + 32 )); TEMP_SRC="eco ${_c}C"; return 0; fi ;;
            esac
        fi ;;
    esac
    _line=$(last_match 'setOutsideTempUIAdvanced::temp =')
    case "$_line" in *'temp = '*) ;; *) return 1;; esac
    after_start "$_line" "$1" "$OLD_DASH" || return 1
    _v=${_line#*temp = }; _v=${_v%% *}; _v=${_v%%.*}
    _u=x; case "$_line" in *'tempunit = '*) _u=${_line##*tempunit = }; _u=${_u%% *}; _u=${_u%%.*};; esac
    case "$_u" in ''|*[!0-9-]*) _u=x;; esac
    case "$_v" in ''|*[!0-9-]*|-40) return 1;; esac
    if [ "$_u" = 1 ]; then
        [ "$_v" -ge -45 ] && [ "$_v" -le 60 ] && { TEMP_F=$(( _v * 9 / 5 + 32 )); TEMP_SRC="dash ${_v}C"; return 0; }
    elif [ "$_u" = 2 ]; then
        [ "$_v" != -1 ] && [ "$_v" -ge -50 ] && [ "$_v" -le 140 ] && { TEMP_F=$_v; TEMP_SRC="dash ${_v}F"; return 0; }
    elif [ "$_u" = x ] && [ "$_v" != -1 ]; then
        # No unit on the line: use the car's saved unit, else the app setting.
        _cu=; read -r _cu < "$STATE/car_unit" 2>/dev/null
        case "$_cu" in 1) _isc=1;; 2) _isc=0;; *) _isc=$(cfg ui_temp_is_c 0);; esac
        if [ "$_isc" = 1 ]; then
            [ "$_v" -ge -45 ] && [ "$_v" -le 60 ] && { TEMP_F=$(( _v * 9 / 5 + 32 )); TEMP_SRC="dash ${_v}C cfg"; return 0; }
        else
            [ "$_v" -ge -50 ] && [ "$_v" -le 140 ] && { TEMP_F=$_v; TEMP_SRC="dash ${_v}F cfg"; return 0; }
        fi
    fi
    return 1
}

# 3.3.2: newest passenger sample logged after the start ($1) into P_LINE/P_OCC/P_BELT.
NL='
'
newest_sample() { _h=$(logcat -d -v time TAS_HS:V '*:S' 2>/dev/null | grep 'OccupancyPa:'); echo "${_h##*"$NL"}"; }
pass_sample() {
    _l=$(newest_sample)
    [ -n "$_l" ] || return 1
    after_start "$_l" "$1" "$OLD_PASS" || return 1
    P_LINE=$_l
    P_OCC=${_l#*OccupancyPa:}; P_OCC=${P_OCC%%[!0-9]*}
    case "$_l" in *SeatBeltPs:*) P_BELT=${_l#*SeatBeltPs:}; P_BELT=${P_BELT%%[!0-9]*};; *) return 1;; esac
    return 0
}
# Passenger seat state from the car (2 off, 3-5 vent, 6-8 heat), or empty.
pass_state() {
    _r=$(service call com.hkmc.micom.usm 584 2>/dev/null)
    case "$_r" in *'Parcel(00000000 0000000'[2-8]' '*) _r=${_r#*"Parcel(00000000 0000000"}; echo "${_r%% *}";; esac
}
pass_manual() {   # a button in Auto Seat that concerns the passenger seat
    [ -f "$RUN/manual.passenger" ] && return 0
    case "$(cat "$RUN/manual.override" 2>/dev/null)" in heat|vent|off|passenger|passenger_heat) return 0;; esac
    return 1
}
pass_send() {     # $1 = seat value; 1 = busy, try again at the next sample
    mkdir "$RUN/actuation.lock" 2>/dev/null || return 1
    if pass_manual || [ -f "$RUN/ign.off" ] || ! still_current "$SESSION"; then rmdir "$RUN/actuation.lock"; return 1; fi
    service call com.hkmc.micom.usm 214 i32 "$1" >/dev/null 2>&1; _rc=$?
    rmdir "$RUN/actuation.lock"
    return 0
}
# Runs until the ignition goes off or a newer start takes over. $1 session, $2 value, $3 word.
watch_passenger() {
    ON=0; SEEN=0; MISS=0; EMPTY=0; EARLY=0; P_PREV=
    log "  passenger: waiting for someone seated and buckled"
    while still_current "$1" && [ ! -f "$RUN/ign.off" ]; do
        if pass_manual; then log "  passenger: button used in Auto Seat; leaving the seat alone"; return 0; fi
        if pass_sample "$1" && [ "$P_LINE" != "$P_PREV" ]; then
            P_PREV=$P_LINE
            NOW_STATE=$(pass_state)
            if [ "$ON" = 1 ]; then
                # Only trust the readback once it has shown what was sent.
                # 3.3.4: two readings of something else, before the sent value
                # was ever seen, also mean someone changed it right away. Heat only:
                # the car's readback of ventilation is not confirmed yet.
                if [ "$NOW_STATE" = "$2" ]; then SEEN=1; MISS=0
                elif [ -n "$NOW_STATE" ]; then MISS=$((MISS + 1)); fi
                if [ -n "$NOW_STATE" ] && [ "$NOW_STATE" != "$2" ] && { [ "$SEEN" = 1 ] || { [ "$2" -ge 6 ] && [ "$MISS" -ge 2 ]; }; }; then
                    log "  passenger: changed by hand (now $NOW_STATE); leaving the seat alone"; return 0
                fi
                if [ "$P_OCC" = 0 ]; then EMPTY=$((EMPTY + 1)); else EMPTY=0; fi
                if [ "$EMPTY" -ge 6 ] && pass_send 2; then
                    ON=0; SEEN=0; EMPTY=0; log "  passenger: seat empty; off (exit $_rc)"
                fi
            else
                # A belt fastened behind an empty seat (two samples) does not count.
                if [ "$P_BELT" = 1 ]; then EARLY=0
                elif [ "$P_OCC" = 0 ]; then EARLY=$((EARLY + 1)); fi
                if [ "$P_OCC" = 1 ] && [ "$P_BELT" = 0 ] && [ "$EARLY" -lt 2 ]; then
                    case "$NOW_STATE" in
                        [3-8]) log "  passenger: already set by hand ($NOW_STATE); leaving the seat alone"; return 0;;
                    esac
                    if pass_send "$2"; then ON=1; MISS=0; EMPTY=0; EARLY=0; log "  passenger $3 $2: seated and buckled (exit $_rc)"; fi
                fi
            fi
        fi
        sleep 4
    done
    [ -f "$RUN/ign.off" ] && log "  passenger: car turned off; stopped watching"
    return 0
}

still_current() { [ "$(cat "$RUN/current.session" 2>/dev/null)" = "$1" ]; }

# One decision for the start whose ignition line is stamped $1.
decide() {
    SESSION=$1
    # What is already in the log belongs to before this start (see after_start).
    OLD_ECO=$(last_match '"outTemperature":'); OLD_DASH=$(last_match 'setOutsideTempUIAdvanced::temp =')
    OLD_PASS=$(newest_sample)
    ENABLED=$(cfg enabled 1); THRESH_F=$(cfg threshold_f 50); WHEEL=$(cfg wheel 1)
    SEAT_DRV=$(cfg seat_drv 0); SEAT_PASS=$(cfg seat_pass 0)
    COOL_ENABLED=$(cfg cool_enabled 0); COOL_ABOVE_F=$(cfg cool_above_f 75)
    VENT_DRV=$(cfg vent_drv 0); VENT_PASS=$(cfg vent_pass 0); MAX_WAIT=$(cfg max_wait 120)
    HEAT_MODE=$(cfg heat_mode 0); VENT_MODE=$(cfg vent_mode 0)
    HT1=$(scfg heat_t1); HT2=$(scfg heat_t2); HT3=$(scfg heat_t3)
    VT1=$(scfg vent_t1); VT2=$(scfg vent_t2); VT3=$(scfg vent_t3)
    if [ "$HEAT_MODE" = 1 ]; then
        _h="heat steps <$HT1/<$HT2/<$HT3 drv=$(scfg heat_drv1)$(scfg heat_drv2)$(scfg heat_drv3) pass=$(scfg heat_pas1)$(scfg heat_pas2)$(scfg heat_pas3) wheel=$(scfg heat_whl1)$(scfg heat_whl2)$(scfg heat_whl3)"
        HEAT_START=$HT1
    else
        _h="heat<$THRESH_F wheel=$WHEEL drv=$SEAT_DRV pass=$SEAT_PASS"
        HEAT_START=$THRESH_F
    fi
    if [ "$VENT_MODE" = 1 ]; then
        _v="vent steps >$VT1/>$VT2/>$VT3 drv=$(scfg vent_drv1)$(scfg vent_drv2)$(scfg vent_drv3) pass=$(scfg vent_pas1)$(scfg vent_pas2)$(scfg vent_pas3)"
        VENT_ON=1; VENT_START=$VT1
    else
        _v="cool=$COOL_ENABLED >$COOL_ABOVE_F vent=$VENT_DRV/$VENT_PASS"
        VENT_ON=$COOL_ENABLED; VENT_START=$COOL_ABOVE_F
    fi
    log "start $SESSION: enabled=$ENABLED $_h $_v"
    [ "$ENABLED" = 1 ] || { log "start $SESSION: disabled; no action"; return 0; }
    if [ "$VENT_ON" = 1 ] && [ "$VENT_START" -le "$HEAT_START" ]; then
        log "start $SESSION: cool-above must exceed heat-below; no action"; return 0
    fi
    if [ "$HEAT_MODE" = 1 ] && { [ "$HT1" -le "$HT2" ] || [ "$HT2" -le "$HT3" ]; }; then
        log "start $SESSION: heating steps out of order; no action"; return 0
    fi
    if [ "$VENT_MODE" = 1 ] && { [ "$VT1" -ge "$VT2" ] || [ "$VT2" -ge "$VT3" ]; }; then
        log "start $SESSION: ventilation steps out of order; no action"; return 0
    fi
    i=0
    while [ "$i" -lt "$MAX_WAIT" ]; do
        still_current "$SESSION" || { log "start $SESSION: replaced by a newer start; no action"; return 0; }
        [ -f "$RUN/ign.off" ] && { log "start $SESSION: car turned off; no action"; return 0; }
        fresh_temp "$SESSION" && break
        sleep 2; i=$((i + 2))
    done
    [ -n "$TEMP_F" ] || { log "start $SESSION: no outside temperature logged within ${MAX_WAIT}s; no action"; return 0; }
    log "start $SESSION: outside ${TEMP_F}F ($TEMP_SRC)"
    echo "$TEMP_F" > "$RUN/last.temp"     # 3.2.0: the app marks the step this temperature uses
    still_current "$SESSION" || { log "start $SESSION: replaced by a newer start; no action"; return 0; }

    # 3.2.0: work out what this temperature asks for, in either mode.
    ACT=none; STEP=""
    if [ "$HEAT_MODE" = 1 ]; then
        for _n in 1 2 3; do eval "_t=\$HT$_n"; [ "$TEMP_F" -lt "$_t" ] && STEP=$_n; done
        if [ -n "$STEP" ]; then
            ACT=heat; WHEEL=$(scfg heat_whl$STEP); SEAT_DRV=$(scfg heat_drv$STEP); SEAT_PASS=$(scfg heat_pas$STEP)
            WHY="${TEMP_F}F < heat step $STEP ($(eval "echo \$HT$STEP")F)"
        fi
    elif [ "$TEMP_F" -lt "$THRESH_F" ]; then
        ACT=heat; WHY="${TEMP_F}F < ${THRESH_F}F"
    fi
    if [ "$ACT" = none ]; then
        if [ "$VENT_MODE" = 1 ]; then
            for _n in 1 2 3; do eval "_t=\$VT$_n"; [ "$TEMP_F" -gt "$_t" ] && STEP=$_n; done
            if [ -n "$STEP" ]; then
                ACT=vent; VENT_DRV=$(scfg vent_drv$STEP); VENT_PASS=$(scfg vent_pas$STEP)
                WHY="${TEMP_F}F > vent step $STEP ($(eval "echo \$VT$STEP")F)"
            fi
        elif [ "$COOL_ENABLED" = 1 ] && [ "$TEMP_F" -gt "$COOL_ABOVE_F" ]; then
            ACT=vent; WHY="${TEMP_F}F > ${COOL_ABOVE_F}F"
        fi
    fi

    LOCK=$RUN/actuation.lock
    PASS_MODE=$(cfg pass_mode 1); PASS_WANT=
    mkdir "$LOCK" 2>/dev/null || { log "start $SESSION: a seat command is already running; no action"; return 0; }
    if [ -f "$RUN/ign.off" ]; then
        rmdir "$LOCK"; log "start $SESSION: car turned off; no action"; return 0
    fi
    still_current "$SESSION" || { rmdir "$LOCK"; log "start $SESSION: replaced by a newer start; no action"; return 0; }
    # Manual wins for this drive: a button pressed in Auto Seat since this start.
    if [ -f "$RUN/manual.override" ]; then
        rmdir "$LOCK"; log "start $SESSION: manual command used this drive; no action"; return 0
    fi
    if [ "$ACT" = heat ] && [ "$WHEEL" != 1 ] && [ "$SEAT_DRV" = 0 ] && [ "$SEAT_PASS" = 0 ]; then
        log "start $SESSION: $WHY; that step is all Off, no action"
    elif [ "$ACT" = vent ] && [ "$VENT_DRV" = 0 ] && [ "$VENT_PASS" = 0 ]; then
        log "start $SESSION: $WHY; that step is all Off, no action"
    elif [ "$ACT" = heat ]; then
        log "start $SESSION: $WHY -> heat"
        if [ "$WHEEL" = 1 ]; then service call com.hkmc.vr 16 i32 1 >/dev/null 2>&1; log "  wheel on (exit $?)"; fi
        if [ "$SEAT_DRV" -ge 1 ] && [ "$SEAT_DRV" -le 3 ]; then _e=$(seat_enum "$SEAT_DRV"); service call com.hkmc.micom.usm 213 i32 "$_e" >/dev/null 2>&1; log "  driver heat $_e (exit $?)"; fi
        if [ "$SEAT_PASS" -ge 1 ] && [ "$SEAT_PASS" -le 3 ]; then
            _e=$(seat_enum "$SEAT_PASS")
            if [ "$PASS_MODE" = 0 ]; then service call com.hkmc.micom.usm 214 i32 "$_e" >/dev/null 2>&1; log "  passenger heat $_e (exit $?)"
            else PASS_WANT=$_e; PASS_WORD=heat; fi
        fi
    elif [ "$ACT" = vent ]; then
        log "start $SESSION: $WHY -> ventilate"
        if [ "$VENT_DRV" -ge 1 ] && [ "$VENT_DRV" -le 3 ]; then _e=$(vent_enum "$VENT_DRV"); service call com.hkmc.micom.usm 213 i32 "$_e" >/dev/null 2>&1; log "  driver vent $_e (exit $?)"; fi
        if [ "$VENT_PASS" -ge 1 ] && [ "$VENT_PASS" -le 3 ]; then
            _e=$(vent_enum "$VENT_PASS")
            if [ "$PASS_MODE" = 0 ]; then service call com.hkmc.micom.usm 214 i32 "$_e" >/dev/null 2>&1; log "  passenger vent $_e (exit $?)"
            else PASS_WANT=$_e; PASS_WORD=vent; fi
        fi
    else
        log "start $SESSION: ${TEMP_F}F; between settings, no action"
    fi
    rmdir "$LOCK"
    [ -n "$PASS_WANT" ] && watch_passenger "$SESSION" "$PASS_WANT" "$PASS_WORD"
    return 0
}

# 3.4.1: the car's temperature unit (1 = C, 2 = F), followed live for as long as
# the service runs, so it also works with automatic off, after a restart and when
# the driver changes it mid-drive. 0, 3 and other values, and -40 placeholder
# lines, are logged while the car starts and are ignored. Never taken from
# "outTemperature" (always C). The app's screen uses it, and
# fresh_temp uses it for a line with no unit; seat decisions do not wait for it.
watch_unit() {
    logcat -v time 'SplitScreenClimateView:D' '*:S' 2>/dev/null |&
    echo "$!" > "$RUN/unit.pid"
    _last=
    while read -p -r _l; do
        case "$_l" in *'setOutsideTempUIAdvanced::temp = '*'tempunit = '*) ;; *) continue;; esac
        _v=${_l#*'temp = '}; _v=${_v%% *}; _v=${_v%%.*}
        [ "$_v" = -40 ] && continue
        _u=${_l##*'tempunit = '}; _u=${_u%%[!0-9.]*}; _u=${_u%%.*}
        [ "$_v$_u" = -12 ] && continue      # -1 in F is "not ready", as in fresh_temp
        case "$_u" in 1|2) [ "$_u" = "$_last" ] || { echo "$_u" > "$STATE/car_unit"; _last=$_u; };; esac
    done
    rm "$RUN/unit.pid" 2>/dev/null      # reader ended: don't leave a dead pid to kill later
}

DECIDE_PID=
STREAM_PID=
UNIT_PID=
stop_helpers() {
    [ -n "$UNIT_PID" ] && kill "$UNIT_PID" 2>/dev/null
    read -r _u < "$RUN/unit.pid" 2>/dev/null && kill "$_u" 2>/dev/null
    rm "$RUN/unit.pid" 2>/dev/null
    [ -n "$STREAM_PID" ] && kill "$STREAM_PID" 2>/dev/null
    [ -n "$DECIDE_PID" ] && kill "$DECIDE_PID" 2>/dev/null
    rm "$RUN/stream.pid" 2>/dev/null
    rm "$RUN/decide.pid" 2>/dev/null
}
trap 'exit 0' HUP INT TERM
trap stop_helpers EXIT

# A leftover log reader from an older copy of this service (stopped without its
# helpers) must not keep running beside this one.
read -r _old < "$RUN/stream.pid" 2>/dev/null && kill "$_old" 2>/dev/null
read -r _old < "$RUN/decide.pid" 2>/dev/null && kill "$_old" 2>/dev/null
read -r _old < "$RUN/unit.pid" 2>/dev/null && kill "$_old" 2>/dev/null
rm "$RUN/unit.pid" 2>/dev/null
read -r _old < "$RUN/service.pid" 2>/dev/null && [ "$_old" != "$$" ] && kill "$_old" 2>/dev/null
echo "$$" > "$RUN/service.pid"
# 3.3.4: a service stopped in the middle of a seat command leaves the command
# lock behind, which would block every later command until the head unit reboots.
# Give a command from the app time to finish, then clear what is left.
if [ -d "$RUN/actuation.lock" ]; then
    sleep 2
    rmdir "$RUN/actuation.lock" 2>/dev/null && log "cleared a command lock left by an earlier run"
fi

watch_unit &
UNIT_PID=$!

begin_start() {    # $1 = ignition line stamp
    echo "$1" > "$RUN/current.session"
    LAST=$1; echo "$1" > "$RUN/last.start"
    # One file per rm: the car's rm stops at the first missing file.
    rm "$RUN/manual.override" 2>/dev/null   # last drive's manual choice no longer applies
    rm "$RUN/manual.passenger" 2>/dev/null
    rm "$RUN/ign.off" 2>/dev/null
    if [ -n "$DECIDE_PID" ] && kill -0 "$DECIDE_PID" 2>/dev/null; then
        log "start $1: earlier start still running; it will stand down"
    fi
    decide "$1" &
    DECIDE_PID=$!
    echo "$DECIDE_PID" > "$RUN/decide.pid"
}

# Starts already handled survive a service restart (but not a reboot), so a
# restart never repeats a decision. On the first run of a boot nothing is
# handled yet: act once for the latest start only, and only if the ignition is
# on now (the car was started before the head unit booted, or this package was
# just installed with the car on). Older starts in the log are never acted on.
LAST=$(cat "$RUN/last.start" 2>/dev/null)
_d=$(logcat -d -b events -v time 'ivi_welcome_ign_on:I' '*:S' 2>/dev/null)
IGN=0; _ts=""; SEEN_OLD=0
while IFS= read -r _x; do
    case "$_x" in *ivi_welcome_ign_on*) SEEN_OLD=$((SEEN_OLD + 1));; esac
    case "$_x" in *ivi_welcome_ign_on*': 1') IGN=1; _ts=$(stamp "$_x");; *ivi_welcome_ign_on*': 0') IGN=0;; esac
done <<EOF
$_d
EOF
if [ "$IGN" = 1 ] && [ "$_ts" != "$LAST" ]; then
    log "service started; ignition on since $_ts"
    begin_start "$_ts"
else
    if [ -n "$_ts" ]; then LAST=$_ts; echo "$LAST" > "$RUN/last.start"; fi
    log "service started; ignition=$IGN; last start handled ${LAST:-none}"
fi

# Follow the ignition live. The stream first replays the lines counted above;
# skip them by position. Their stamps cannot be trusted for this: in December a
# boot-time "01-01" line looks newer than a "12-xx" one (New Year rule).
logcat -b events -v time 'ivi_welcome_ign_on:I' '*:S' 2>/dev/null |&
STREAM_PID=$!
echo "$STREAM_PID" > "$RUN/stream.pid"
while read -p -r line; do
    case "$line" in *ivi_welcome_ign_on*) ;; *) continue;; esac
    if [ "$SEEN_OLD" -gt 0 ]; then SEEN_OLD=$((SEEN_OLD - 1)); continue; fi
    ts=$(stamp "$line")     # everything from here on is live, whatever its date says
    case "$line" in
        *ivi_welcome_ign_on*': 0') IGN=0; : > "$RUN/ign.off" ;;
        *ivi_welcome_ign_on*': 1')
            if [ "$IGN" = 1 ]; then      # repeated ON with no OFF between: same start
                LAST=$ts; echo "$LAST" > "$RUN/last.start"
            else
                IGN=1; begin_start "$ts"
            fi ;;
    esac
done
log "ignition log stream ended; NEMESIS will restart the service"
exit 1
