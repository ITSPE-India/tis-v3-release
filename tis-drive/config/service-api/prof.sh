#!/bin/bash
while true;
do
	echo "$(ps -o %cpu= -p 37926)" >> cprof
	echo "$(ps -o %mem= -p 37926)" >> memprof
	sleep 1
done
