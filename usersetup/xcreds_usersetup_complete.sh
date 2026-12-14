#!/bin/bash

curtains="/Applications/XCreds.app/Contents/MacOS/curtains"

if [ -e /tmp/.xcreds_usersetup_complete ]; then 
	"${curtains}" off
#	/usr/bin/killall loginwindow
	
	rm /tmp/.xcreds_usersetup_complete
     reboot
fi
