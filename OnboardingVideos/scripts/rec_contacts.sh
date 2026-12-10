source ${0:A:h}/common.sh
xcrun simctl launch --terminate-running-process $U com.alexgreen.Planner -seedDemoData -hideStatusBar -demoScene contacts >/dev/null; sleep 8
# Note: The demo scene opens the right page (list or calendar) itself.
tap 120 145            # open Today's planner
sleep 2
# Warm-up: the contact card loads slowly the first time.
tap 220 318; sleep 5; tap 42 108; sleep 2
rec_start contacts
sleep 1.5
tap 220 318            # birthday chip (a third of the way down)
sleep 2.5
# Slowly scroll down the contact card (axe adds ~40% to drag durations).
axe drag --start-x 220 --start-y 760 --end-x 220 --end-y 400 --duration 2.2 --steps 600 --udid $U >/dev/null
sleep 1.5
tap 42 108             # close
sleep 2.5
rec_stop
