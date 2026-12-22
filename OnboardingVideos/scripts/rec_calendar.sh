source ${0:A:h}/common.sh
xcrun simctl launch --terminate-running-process $U com.alexgreen.Planner -seedDemoData -hideStatusBar -demoScene calendar -demoTimeScale 2 >/dev/null
# Note: The demo scene opens the calendar page and scrolls it itself: 2s pause, 10s down, 2s pause,
# 10s back up, repeating every 24s. `-demoTimeScale 2` runs it at half speed (48s cycle), and
# `vidtool retime <in> <out> <start> <start+48> 2` turns one full cycle back into a smooth 60 fps loop.
sleep 8
rec_start calendar
sleep 110
rec_stop
