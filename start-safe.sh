#!/bin/bash
cd /workspaces/BAD-Randoms-SMP-S4/mc || exit 1

java -Xms2G -Xmx5800M -jar server.jar nogui
