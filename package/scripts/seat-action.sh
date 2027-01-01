#!/system/bin/sh
# 3.4.1 (written with Claude): "read" also returns the car's temperature unit.
# Short, fixed-argument entry point. Keep shell bodies out of the NEMESIS socket.
# 3.2.0 (written with Claude): "save" also takes the temperature-step settings
# (34 values instead of 11; the 11-value form still works), and "read" also
# returns them plus the outside temperature of the last start.
export PATH=/data/nemesis/bin:/sbin:/vendor/bin:/system/sbin:/system/bin:/system/xbin
STATE=/data/nemesis/state/coldstart.heat
LOCKBASE=/dev/seat-comfort
SERVICE=service
umask 077
mkdir -p "$STATE" || exit 1
BASE_KEYS="enabled threshold_f wheel seat_drv seat_pass ui_temp_is_c cool_enabled cool_above_f vent_drv vent_pass diag"
STEP_KEYS="heat_mode heat_t1 heat_t2 heat_t3 heat_drv1 heat_drv2 heat_drv3 heat_pas1 heat_pas2 heat_pas3 heat_whl1 heat_whl2 heat_whl3 vent_mode vent_t1 vent_t2 vent_t3 vent_drv1 vent_drv2 vent_drv3 vent_pas1 vent_pas2 vent_pas3"
PASS_KEYS="pass_mode"   # 3.3.3: 1 = passenger only when seated and buckled
diag() {
    [ "$(cat "$STATE/diag" 2>/dev/null)" = 1 ] || return 0
    echo "manual $(date 2>/dev/null): $*" >> "$STATE/diag.log"
}
fail() { echo "ERR $*"; diag "ERROR $*"; exit 1; }
level() { case "$1" in 0|1|2|3) ;; *) fail 'invalid seat level';; esac; }
flag() { case "$1" in 0|1) ;; *) fail 'invalid flag';; esac; }
number() { case "$1" in ''|*[!0-9]*) fail 'invalid numeric setting';; esac; }
mode=$1
shift
case "$mode" in
    heat) [ "$#" = 3 ] || fail 'heat argument count'; flag "$1"; level "$2"; level "$3";;
    vent) [ "$#" = 2 ] || fail 'vent argument count'; level "$1"; level "$2";;
    driver|passenger|driver_heat|passenger_heat) [ "$#" = 1 ] || fail 'seat argument count'; level "$1";;
    off) [ "$#" = 0 ] || fail 'off argument count';;
    save)
        [ "$#" = 11 ] || [ "$#" = 34 ] || [ "$#" = 35 ] || fail 'settings argument count'
        for value in "$@"; do number "$value"; done
        flag "$1"; [ "$2" -le 80 ] || fail 'heating threshold range'
        flag "$3"; level "$4"; level "$5"; flag "$6"; flag "$7"
        [ "$8" -le 120 ] || fail 'ventilation threshold range'
        level "$9"; level "${10}"; flag "${11}"
        heat_start=$2; vent_start=; [ "$7" = 1 ] && vent_start=$8
        if [ "$#" -ge 34 ]; then
            [ "$#" = 34 ] || flag "${35}"
            # heat: mode, three temperatures (warmest first), driver x3, passenger x3, wheel x3
            flag "${12}"
            for t in "${13}" "${14}" "${15}"; do [ "$t" -le 80 ] || fail 'heating step range'; done
            [ "${13}" -gt "${14}" ] && [ "${14}" -gt "${15}" ] || fail 'heating steps must get colder from left to right'
            for v in "${16}" "${17}" "${18}" "${19}" "${20}" "${21}"; do level "$v"; done
            for v in "${22}" "${23}" "${24}"; do flag "$v"; done
            # vent: mode, three temperatures (coolest first), driver x3, passenger x3
            flag "${25}"
            for t in "${26}" "${27}" "${28}"; do [ "$t" -le 120 ] || fail 'ventilation step range'; done
            [ "${26}" -lt "${27}" ] && [ "${27}" -lt "${28}" ] || fail 'ventilation steps must get hotter from left to right'
            for v in "${29}" "${30}" "${31}" "${32}" "${33}" "${34}"; do level "$v"; done
            [ "${12}" = 1 ] && heat_start=${13}
            [ "${25}" = 1 ] && vent_start=${26}
        fi
        if [ -n "$vent_start" ] && [ "$vent_start" -le "$heat_start" ]; then
            fail 'ventilation threshold must exceed heating threshold'
        fi
        ;;
    read)
        [ "$#" = 0 ] || fail 'read argument count'
        for key in $BASE_KEYS $STEP_KEYS $PASS_KEYS; do
            value=$(cat "$STATE/$key" 2>/dev/null)
            echo "$key=$value"
        done
        echo "last_temp_f=$(cat "$LOCKBASE/last.temp" 2>/dev/null)"
        # 3.4.1: the car's unit as the service saved it. No log search here: on the
        # car it ran past the app's time limit and the settings did not load.
        echo "car_unit=$(cat "$STATE/car_unit" 2>/dev/null)"
        echo CONFIG_READ
        exit 0
        ;;
    *) fail 'unknown action';;
esac
mkdir -p "$LOCKBASE" || fail 'cannot create command lock directory'
LOCK=$LOCKBASE/actuation.lock
mkdir "$LOCK" 2>/dev/null || fail 'another seat command is active'
trap 'rmdir "$LOCK"' EXIT
trap 'exit 1' HUP INT TERM
diag "BEGIN $mode args=$*"
case "$mode" in
    heat|vent|driver|passenger|driver_heat|passenger_heat|off)
        # Prevent a startup temperature wait from later undoing manual intent.
        echo "$mode" > "$LOCKBASE/manual.override" || fail 'could not record manual priority'
        # 3.3.4: a passenger choice is remembered for the whole drive, even if a
        # driver button is pressed right after it.
        case "$mode" in heat|vent|off|passenger|passenger_heat) : > "$LOCKBASE/manual.passenger" ;; esac
        ;;
esac
call() {
    reply=$("$SERVICE" call "$1" "$2" i32 "$3" 2>&1)
    rc=$?
    diag "service=$1 transaction=$2 value=$3 exit=$rc reply=$reply"
    [ "$rc" = 0 ] || { echo "ERR service call: $reply"; return 1; }
    case "$reply" in
        *'Parcel(00000000'*) return 0;;
        *) echo "ERR unexpected service reply: $reply"; return 1;;
    esac
}
seat() { call com.hkmc.micom.usm "$1" "$2"; }
case "$mode" in
    save)
        keys=$BASE_KEYS; [ "$#" -ge 34 ] && keys="$BASE_KEYS $STEP_KEYS"
        [ "$#" = 35 ] && keys="$keys $PASS_KEYS"
        for key in $keys; do
            # Same simple write used by the original on-car settings app.
            # Do not depend on mv, which is not verified on this head unit.
            echo "$1" > "$STATE/$key" || fail "could not save $key; settings may be partially written"
            shift
        done
        ;;
    heat)
        if [ "$1" = 1 ]; then call com.hkmc.vr 16 1 || exit 1; fi
        if [ "$2" -gt 0 ]; then seat 213 $(($2 + 5)) || exit 1; fi
        if [ "$3" -gt 0 ]; then seat 214 $(($3 + 5)) || exit 1; fi
        ;;
    vent)
        if [ "$1" -gt 0 ]; then seat 213 $(($1 + 2)) || exit 1; fi
        if [ "$2" -gt 0 ]; then seat 214 $(($2 + 2)) || exit 1; fi
        ;;
    driver_heat|passenger_heat)
        if [ "$mode" = driver_heat ]; then transaction=213; else transaction=214; fi
        if [ "$1" = 0 ]; then value=2; else value=$(($1 + 5)); fi
        seat "$transaction" "$value" || exit 1
        ;;
    driver|passenger)
        if [ "$mode" = driver ]; then transaction=213; else transaction=214; fi
        if [ "$1" = 0 ]; then value=2; else value=$(($1 + 2)); fi
        seat "$transaction" "$value" || exit 1
        ;;
    off)
        failed=0
        call com.hkmc.vr 16 0 || failed=1
        seat 213 2 || failed=1
        seat 214 2 || failed=1
        [ "$failed" = 0 ] || exit 1
        ;;
esac
diag "DONE $mode"
echo COMMANDS_ACCEPTED
