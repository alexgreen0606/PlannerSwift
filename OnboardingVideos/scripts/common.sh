U=F01CD168-70AD-4217-8CBD-E4CA5D1A8D06
S=${0:A:h}/../build; mkdir -p $S/raw  # raw recordings land in OnboardingVideos/build/raw
fresh() { xcrun simctl launch --terminate-running-process $U com.alexgreen.Planner -seedDemoData >/dev/null; sleep 8; }
rec_start() { xcrun simctl io $U recordVideo --codec=h264 --force $S/raw/$1.mp4 >/dev/null 2>&1 & REC=$!; sleep 1.5; }
rec_stop() { kill -INT $REC; wait $REC 2>/dev/null; sleep 0.5; }
tap() { axe tap -x $1 -y $2 --udid $U >/dev/null; }
