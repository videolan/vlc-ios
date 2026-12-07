#!/bin/sh
# Author: Felix Paul Kühne <fkuehne # videolan.org>
# Copyright (C) 2026 VideoLAN
#
# Refer to the COPYING file of the official project for license.

set -e

usage()
{
cat << EOF
usage: $0 [options]

Captures the VLC-iOS-Screenshots UI test flows on simulators that already
contain sample content. The app is reinstalled over the existing one, so the
content prepared in the simulator is kept. iPhone Duo is captured twice, with
the device closed and then opened in Device Hub. For the release shots, it is
only captured closed, in portrait and then in landscape.

OPTIONS
   -d <device>      Simulator name or UDID, repeatable (default: all booted simulators)
   -l <lang[:loc]>  Language and optional locale, e.g. de or pt-BR:pt_BR, repeatable (default: en, App Store languages with -r)
   -a <appearance>  light or dark, repeatable (default: light and dark, light with -r)
   -t <test>        Only run the given test method, e.g. test15Radio, repeatable
   -r               Only capture the App Store release shots
   -D <display>     On iPhone Duo, only capture the outer or inner display (default: both, only outer with -r)
   -o <directory>   Output directory (default: build/screenshots in the repository root)
   -s               Skip building and reuse the previous build products
   -h               Show this help
EOF
}

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
ROOT_DIR=$(cd "$SCRIPT_DIR/../../.." && pwd)

DEVICES=""
LANGUAGES=""
APPEARANCES=""
ONLY_TESTING=""
RELEASE=no
RELEASE_PORTRAIT_TESTS="test01VideoList test03AudioArtists test05AudioTracks"
RELEASE_LANDSCAPE_TESTS="test13VideoPlayer"
RELEASE_LANGUAGES="en-GB ar-SA ca cs da de-DE el es-ES es-MX fi fr-FR he hu id it ja ko ms
nb:nb_NO nl-NL pl pt-BR pt-PT ro ru sk sl-SI sv th tr uk zh-Hans zh-Hant"
DUO_SCREENS="outer inner"
OUTPUT_DIR="$ROOT_DIR/build/screenshots"
SKIP_BUILD=no
DERIVED_DATA_DIR="$ROOT_DIR/build/screenshots-DerivedData"
TEST_BUNDLE="VLC-iOS-Screenshots"
TEST_CLASS="Screenshot"

while getopts "d:l:a:t:rD:o:sh" OPTION
do
    case $OPTION in
        d)
            DEVICES="$DEVICES
$OPTARG"
            ;;
        l)
            LANGUAGES="$LANGUAGES $OPTARG"
            ;;
        a)
            APPEARANCES="$APPEARANCES $OPTARG"
            ;;
        t)
            ONLY_TESTING="$ONLY_TESTING -only-testing:$TEST_BUNDLE/$TEST_CLASS/$OPTARG"
            ;;
        r)
            RELEASE=yes
            ;;
        D)
            case $OPTARG in
                outer|inner)
                    DUO_SCREENS="$OPTARG"
                    ;;
                *)
                    usage
                    exit 1
                    ;;
            esac
            ;;
        o)
            OUTPUT_DIR="$OPTARG"
            ;;
        s)
            SKIP_BUILD=yes
            ;;
        h)
            usage
            exit 0
            ;;
        *)
            usage
            exit 1
            ;;
    esac
done

[ -z "$LANGUAGES" ] && [ "$RELEASE" = "yes" ] && LANGUAGES="$RELEASE_LANGUAGES"
[ -z "$LANGUAGES" ] && LANGUAGES="en"
mkdir -p "$OUTPUT_DIR"
OUTPUT_DIR=$(cd "$OUTPUT_DIR" && pwd)
[ -z "$APPEARANCES" ] && [ "$RELEASE" = "yes" ] && APPEARANCES="light"
[ -z "$APPEARANCES" ] && APPEARANCES="light dark"

info()
{
    printf '\033[1;32m[screenshots]\033[0m %s\n' "$1"
}

fail()
{
    printf '\033[1;31m[screenshots]\033[0m %s\n' "$1" >&2
    exit 1
}

prompt()
{
    printf '\033[1;33m[screenshots]\033[0m %s, then press Return ' "$1"
    read -r CONFIRMATION
}

only_testing()
{
    for TEST in "$@"
    do
        printf ' -only-testing:%s/%s/%s' "$TEST_BUNDLE" "$TEST_CLASS" "$TEST"
    done
}

[ "$RELEASE" = "yes" ] && ONLY_TESTING=$(only_testing $RELEASE_PORTRAIT_TESTS $RELEASE_LANDSCAPE_TESTS)

simulator_line()
{
    MATCHES=$(xcrun simctl list devices available | grep -F -e "($1)" -e "    $1 (" || true)
    BOOTED=$(echo "$MATCHES" | grep -F "(Booted)" | head -n 1)
    if [ -n "$BOOTED" ]; then
        echo "$BOOTED"
    else
        echo "$MATCHES" | tail -n 1
    fi
}

if [ -z "$DEVICES" ]; then
    DEVICES=$(xcrun simctl list devices booted | grep -E '\([0-9A-F-]{36}\)' | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')
    [ -z "$DEVICES" ] && fail "No booted simulator, pass one with -d"
fi

if [ "$SKIP_BUILD" = "no" ]; then
    info "Building $TEST_BUNDLE"
    xcodebuild build-for-testing \
        -workspace "$ROOT_DIR/VLC.xcworkspace" \
        -scheme "$TEST_BUNDLE" \
        -configuration Debug \
        -destination "generic/platform=iOS Simulator" \
        -derivedDataPath "$DERIVED_DATA_DIR" \
        -quiet
fi

XCTESTRUN=$(find "$DERIVED_DATA_DIR/Build/Products" -maxdepth 1 -name "${TEST_BUNDLE}_*.xctestrun" 2>/dev/null | head -n 1)
[ -z "$XCTESTRUN" ] && fail "No xctestrun file in $DERIVED_DATA_DIR, run without -s first"
RUN_XCTESTRUN="$(dirname "$XCTESTRUN")/screenshots-run.xctestrun"

XCODEBUILD_PID=""
trap '[ -n "$XCODEBUILD_PID" ] && kill "$XCODEBUILD_PID" 2>/dev/null; exit 130' INT TERM

DEFAULT_IFS=$IFS
IFS='
'
for DEVICE in $DEVICES
do
    IFS=$DEFAULT_IFS
    [ -z "$DEVICE" ] && continue

    LINE=$(simulator_line "$DEVICE")
    [ -z "$LINE" ] && fail "Unknown simulator $DEVICE"
    UDID=$(echo "$LINE" | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')
    NAME=$(echo "$LINE" | sed -E 's/^ *(.*) \([0-9A-F-]{36}\).*/\1/')

    info "Preparing $NAME ($UDID)"
    xcrun simctl boot "$UDID" 2>/dev/null || true
    xcrun simctl bootstatus "$UDID" > /dev/null
    xcrun simctl status_bar "$UDID" override \
        --time "9:41" \
        --dataNetwork wifi --wifiMode active --wifiBars 3 \
        --cellularMode active --cellularBars 4 --operatorName "" \
        --batteryState charged --batteryLevel 100

    SCREENS=main
    INTEGRATED_SCREENS=$(xcrun simctl io "$UDID" enumerate | grep -c 'Screen Type: Integrated' || true)
    if [ "$INTEGRATED_SCREENS" -gt 1 ]; then
        SCREENS="$DUO_SCREENS"
        [ "$RELEASE" = "yes" ] && SCREENS="outer-portrait outer-landscape"
    fi

    for SCREEN in $SCREENS
    do
        TESTING="$ONLY_TESTING"
        case $SCREEN in
            outer)
                FOLDER="$NAME (Outer)"
                prompt "Close $NAME in Device Hub"
                ;;
            inner)
                FOLDER="$NAME (Inner)"
                prompt "Open $NAME in Device Hub"
                ;;
            outer-portrait)
                FOLDER="$NAME (Outer)"
                TESTING=$(only_testing $RELEASE_PORTRAIT_TESTS)
                prompt "Close $NAME in Device Hub and hold it in portrait"
                ;;
            outer-landscape)
                FOLDER="$NAME (Outer)"
                TESTING=$(only_testing $RELEASE_LANDSCAPE_TESTS)
                prompt "Keep $NAME closed and turn it to landscape in Device Hub"
                ;;
            *)
                FOLDER="$NAME"
                ;;
        esac

        for APPEARANCE in $APPEARANCES
        do
            xcrun simctl ui "$UDID" appearance "$APPEARANCE"

            for LANGUAGE_SPEC in $LANGUAGES
            do
                LANGUAGE=${LANGUAGE_SPEC%%:*}
                LOCALE=${LANGUAGE_SPEC#*:}
                [ "$LOCALE" = "$LANGUAGE_SPEC" ] && LOCALE=$(echo "$LANGUAGE" | tr '-' '_')

                DESTINATION_DIR="$OUTPUT_DIR/$FOLDER/$LANGUAGE/$APPEARANCE"
                RESULT_BUNDLE="$OUTPUT_DIR/results/$FOLDER-$LANGUAGE-$APPEARANCE.xcresult"
                mkdir -p "$DESTINATION_DIR" "$OUTPUT_DIR/results"
                [ -z "$TESTING" ] && rm -f "$DESTINATION_DIR"/*.png
                rm -rf "$RESULT_BUNDLE"

                cp "$XCTESTRUN" "$RUN_XCTESTRUN"
                ENVIRONMENT="$TEST_BUNDLE.EnvironmentVariables"
                plutil -replace "$ENVIRONMENT.VLC_SCREENSHOTS_OUTPUT" -string "$DESTINATION_DIR" "$RUN_XCTESTRUN"
                plutil -replace "$ENVIRONMENT.VLC_SCREENSHOTS_LANGUAGE" -string "$LANGUAGE" "$RUN_XCTESTRUN"
                plutil -replace "$ENVIRONMENT.VLC_SCREENSHOTS_LOCALE" -string "$LOCALE" "$RUN_XCTESTRUN"
                plutil -replace "$ENVIRONMENT.VLC_SCREENSHOTS_STORE_SHOTS_ONLY" -string "$RELEASE" "$RUN_XCTESTRUN"

                info "Capturing $FOLDER, $LANGUAGE ($LOCALE), $APPEARANCE"
                # shellcheck disable=SC2086
                xcodebuild test-without-building \
                    -xctestrun "$RUN_XCTESTRUN" \
                    -destination "id=$UDID" \
                    -resultBundlePath "$RESULT_BUNDLE" \
                    -collect-test-diagnostics never \
                    $TESTING \
                    -quiet &
                XCODEBUILD_PID=$!
                if ! wait "$XCODEBUILD_PID"; then
                    printf '\033[1;33m[screenshots]\033[0m Some flows failed for %s, %s, %s, see %s\n' \
                        "$FOLDER" "$LANGUAGE" "$APPEARANCE" "$RESULT_BUNDLE" >&2
                fi
                XCODEBUILD_PID=""
            done
        done
    done

    xcrun simctl status_bar "$UDID" clear
done

info "Screenshots are in $OUTPUT_DIR"
