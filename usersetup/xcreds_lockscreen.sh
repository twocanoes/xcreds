#!/bin/sh
user=$(whoami)
curtains="/Applications/XCreds.app/Contents/MacOS/curtains"
touch_file="/tmp/.xcreds_usersetup_complete"

/usr/bin/logger "running $0"
if [ -e "${curtains}" ]; then
	/usr/bin/logger "XCREDS_LOG $0: Preparing user login..."
	"${curtains}" on "Caching user setup (${user}). Please wait about 30 seconds..."
	sleep 30
	/usr/bin/logger "XCREDS_LOG $0:Touching file to complete"
	/usr/bin/touch "${touch_file}"
fi
