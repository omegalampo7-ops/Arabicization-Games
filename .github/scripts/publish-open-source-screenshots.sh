#!/usr/bin/env bash
# Publishing is off on this branch. The frames and the APK stay in the workflow artifact and on
# the ar-031-arfix-out branch. The workflow runs this step unconditionally, so without this file
# the job ends in exit 127 even when the build and the capture succeeded.
echo "publish skipped on this branch: frames and APK stay in the artifact and on ar-031-arfix-out"
exit 0
