source ${0:A:h}/common.sh
xcrun simctl launch --terminate-running-process $U com.alexgreen.Planner -seedDemoData -hideStatusBar -demoScene location >/dev/null; sleep 8
# Note: The demo scene opens the right page (list or calendar) itself.
tap 120 145            # open Today's planner (location: Madison)
sleep 2.5
rec_start location
sleep 1.5
tap 220 318            # location chip (a third of the way down)
sleep 1.4
tap 220 226            # focus search: keyboard up, current-location button sits above it
sleep 1.4
tap 220 588            # "Milwaukee, WI" current-location search
sleep 2.4
tap 150 320            # select Milwaukee, WI
sleep 0.9
tap 397 104            # save & close
sleep 2.2
tap 220 318            # location chip again
sleep 1.6
tap 115 496            # Madison
sleep 0.9
tap 397 104            # save & close
sleep 2.5
rec_stop
