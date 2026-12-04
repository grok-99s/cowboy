#!/bin/bash
# Runs inside WSL2: starts both listeners in the foreground of this wsl.exe session.
cd /root/probe
escript ws_server.escript /root/cowboy-master 18080 /root/probe > /tmp/server-master.log 2>&1 &
escript ws_server.escript /root/cowboy-pr 18081 /root/probe > /tmp/server-pr.log 2>&1 &
wait
