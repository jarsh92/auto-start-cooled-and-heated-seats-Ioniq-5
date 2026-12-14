#!/system/bin/sh
# Auto Seat 3.0.1 - autoseat.heat/apply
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
seat_enum() { case "$1" in 1) echo 6;; 2) echo 7;; 3) echo 8;; *) echo 2;; esac; }
vent_enum() { case "$1" in 1) echo 3;; 2) echo 4;; 3) echo 5;; *) echo 2;; esac; }

# Logcat time stamps look like "11-28 23:34:37.130". The head-unit clock reads
# 01-01 (2015) for the first seconds after boot, then jumps to the real time, so
# a later line always compares greater, except across New Year's midnight.
newer() {   # is $1 strictly later than $2 ?
    [ -z "$2" ] && return 0
    case "$2" in 12-*) case "$1" in 01-*) return 0;; esac;; esac
    [[ "$1" > "$2" ]]
}
stamp() { echo "${1%% [IDVWEF]/*}"; }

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
        if newer "$(stamp "$_line")" "$1"; then
            _c=${_line#*\"outTemperature\":}; _c=${_c%%[!0-9-]*}
            case "$_c" in ''|*[!0-9-]*|-40) ;; *)
                if [ "$_c" -ge -50 ] && [ "$_c" -le 60 ]; then TEMP_F=$(( _c * 9 / 5 + 32 )); TEMP_SRC="eco ${_c}C"; return 0; fi ;;
            esac
        fi ;;
    esac
    _line=$(last_match 'setOutsideTempUIAdvanced::temp =')
    case "$_line" in *'temp = '*) ;; *) return 1;; esac
    newer "$(stamp "$_line")" "$1" || return 1
    _v=${_line#*temp = }; _v=${_v%% *}; _v=${_v%%.*}
    _u=x; case "$_line" in *'tempunit = '*) _u=${_line##*tempunit = }; _u=${_u%% *}; _u=${_u%%.*};; esac
    case "$_u" in ''|*[!0-9-]*) _u=x;; esac
    case "$_v" in ''|*[!0-9-]*|-40) return 1;; esac
    if [ "$_u" = 1 ]; then
        [ "$_v" -ge -45 ] && [ "$_v" -le 60 ] && { TEMP_F=$(( _v * 9 / 5 + 32 )); TEMP_SRC="dash ${_v}C"; return 0; }
    elif [ "$_u" = 2 ]; then
        [ "$_v" != -1 ] && [ "$_v" -ge -50 ] && [ "$_v" -le 140 ] && { TEMP_F=$_v; TEMP_SRC="dash ${_v}F"; return 0; }
    elif [ "$_u" = x ] && [ "$_v" != -1 ]; then
        if [ "$(cfg ui_temp_is_c 0)" = 1 ]; then
            [ "$_v" -ge -45 ] && [ "$_v" -le 60 ] && { TEMP_F=$(( _v * 9 / 5 + 32 )); TEMP_SRC="dash ${_v}C cfg"; return 0; }
        else
            [ "$_v" -ge -50 ] && [ "$_v" -le 140 ] && { TEMP_F=$_v; TEMP_SRC="dash ${_v}F cfg"; return 0; }
        fi
    fi
    return 1
}

still_current() { [ "$(cat "$RUN/current.session" 2>/dev/null)" = "$1" ]; }

# One decision for the start whose ignition line is stamped $1.
decide() {
    SESSION=$1
    ENABLED=$(cfg enabled 1); THRESH_F=$(cfg threshold_f 50); WHEEL=$(cfg wheel 1)
    SEAT_DRV=$(cfg seat_drv 0); SEAT_PASS=$(cfg seat_pass 0)
    COOL_ENABLED=$(cfg cool_enabled 0); COOL_ABOVE_F=$(cfg cool_above_f 75)
    VENT_DRV=$(cfg vent_drv 0); VENT_PASS=$(cfg vent_pass 0); MAX_WAIT=$(cfg max_wait 120)
    log "start $SESSION: enabled=$ENABLED heat<$THRESH_F wheel=$WHEEL drv=$SEAT_DRV pass=$SEAT_PASS cool=$COOL_ENABLED >$COOL_ABOVE_F vent=$VENT_DRV/$VENT_PASS"
    [ "$ENABLED" = 1 ] || { log "start $SESSION: disabled; no action"; return 0; }
    if [ "$COOL_ENABLED" = 1 ] && [ "$COOL_ABOVE_F" -le "$THRESH_F" ]; then
        log "start $SESSION: cool-above must exceed heat-below; no action"; return 0
    fi
    i=0
    while [ "$i" -lt "$MAX_WAIT" ]; do
        still_current "$SESSION" || { log "start $SESSION: replaced by a newer start; no action"; return 0; }
        fresh_temp "$SESSION" && break
        sleep 2; i=$((i + 2))
    done
    [ -n "$TEMP_F" ] || { log "start $SESSION: no outside temperature logged within ${MAX_WAIT}s; no action"; return 0; }
    log "start $SESSION: outside ${TEMP_F}F ($TEMP_SRC)"
    still_current "$SESSION" || { log "start $SESSION: replaced by a newer start; no action"; return 0; }

    LOCK=$RUN/actuation.lock
    mkdir "$LOCK" 2>/dev/null || { log "start $SESSION: a seat command is already running; no action"; return 0; }
    # Manual wins for this drive: a button pressed in Auto Seat since this start.
    if [ -f "$RUN/manual.override" ]; then
        rmdir "$LOCK"; log "start $SESSION: manual command used this drive; no action"; return 0
    fi
    if [ "$TEMP_F" -lt "$THRESH_F" ]; then
        log "start $SESSION: ${TEMP_F}F < ${THRESH_F}F -> heat"
        if [ "$WHEEL" = 1 ]; then service call com.hkmc.vr 16 i32 1 >/dev/null 2>&1; log "  wheel on (exit $?)"; fi
        if [ "$SEAT_DRV" -ge 1 ] && [ "$SEAT_DRV" -le 3 ]; then _e=$(seat_enum "$SEAT_DRV"); service call com.hkmc.micom.usm 213 i32 "$_e" >/dev/null 2>&1; log "  driver heat $_e (exit $?)"; fi
        if [ "$SEAT_PASS" -ge 1 ] && [ "$SEAT_PASS" -le 3 ]; then _e=$(seat_enum "$SEAT_PASS"); service call com.hkmc.micom.usm 214 i32 "$_e" >/dev/null 2>&1; log "  passenger heat $_e (exit $?)"; fi
    elif [ "$COOL_ENABLED" = 1 ] && [ "$TEMP_F" -gt "$COOL_ABOVE_F" ]; then
        log "start $SESSION: ${TEMP_F}F > ${COOL_ABOVE_F}F -> ventilate"
        if [ "$VENT_DRV" -ge 1 ] && [ "$VENT_DRV" -le 3 ]; then _e=$(vent_enum "$VENT_DRV"); service call com.hkmc.micom.usm 213 i32 "$_e" >/dev/null 2>&1; log "  driver vent $_e (exit $?)"; fi
        if [ "$VENT_PASS" -ge 1 ] && [ "$VENT_PASS" -le 3 ]; then _e=$(vent_enum "$VENT_PASS"); service call com.hkmc.micom.usm 214 i32 "$_e" >/dev/null 2>&1; log "  passenger vent $_e (exit $?)"; fi
    else
        log "start $SESSION: ${TEMP_F}F; between settings, no action"
    fi
    rmdir "$LOCK"
    return 0
}

DECIDE_PID=
STREAM_PID=
stop_helpers() {
    [ -n "$STREAM_PID" ] && kill "$STREAM_PID" 2>/dev/null
    [ -n "$DECIDE_PID" ] && kill "$DECIDE_PID" 2>/dev/null
    rm "$RUN/stream.pid" "$RUN/decide.pid" 2>/dev/null
}
trap 'exit 0' HUP INT TERM
trap stop_helpers EXIT

# A leftover log reader from an older copy of this service (stopped without its
# helpers) must not keep running beside this one.
read -r _old < "$RUN/stream.pid" 2>/dev/null && kill "$_old" 2>/dev/null
read -r _old < "$RUN/decide.pid" 2>/dev/null && kill "$_old" 2>/dev/null
read -r _old < "$RUN/service.pid" 2>/dev/null && [ "$_old" != "$$" ] && kill "$_old" 2>/dev/null
echo "$$" > "$RUN/service.pid"

begin_start() {    # $1 = ignition line stamp
    echo "$1" > "$RUN/current.session"
    LAST=$1; echo "$1" > "$RUN/last.start"
    rm "$RUN/manual.override" 2>/dev/null   # last drive's manual choice no longer applies
    if [ -n "$DECIDE_PID" ] && kill -0 "$DECIDE_PID" 2>/dev/null; then
        log "start $1: earlier start still waiting; it will stand down"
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
IGN=0; _ts=""
while IFS= read -r _x; do
    case "$_x" in *ivi_welcome_ign_on*': 1') IGN=1; _ts=$(stamp "$_x");; *ivi_welcome_ign_on*': 0') IGN=0;; esac
done <<EOF
$_d
EOF
if [ "$IGN" = 1 ] && newer "$_ts" "$LAST"; then
    log "service started; ignition on since $_ts"
    begin_start "$_ts"
else
    if [ -n "$_ts" ] && newer "$_ts" "$LAST"; then LAST=$_ts; echo "$LAST" > "$RUN/last.start"; fi
    log "service started; ignition=$IGN; last start handled ${LAST:-none}"
fi

# Follow the ignition live. The stream first replays lines still in the log;
# anything at or before LAST is history and is skipped.
logcat -b events -v time 'ivi_welcome_ign_on:I' '*:S' 2>/dev/null |&
STREAM_PID=$!
echo "$STREAM_PID" > "$RUN/stream.pid"
while read -p -r line; do
    ts=$(stamp "$line")
    newer "$ts" "$LAST" || continue
    case "$line" in
        *ivi_welcome_ign_on*': 0') IGN=0 ;;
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
