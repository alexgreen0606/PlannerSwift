source ${0:A:h}/common.sh
xcrun simctl launch --terminate-running-process $U com.alexgreen.Planner -seedDemoData -hideStatusBar -demoScene calendar >/dev/null
# Note: The demo scene opens the calendar page and scrolls it itself: 2s pause, 10s down, 2s pause,
# 10s back up, repeating every 34s. Recording one full cycle after the first lets the video be trimmed
# to an exact loop.
sleep 8
rec_start calendar
sleep 60
rec_stop
