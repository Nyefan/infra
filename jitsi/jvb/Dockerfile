FROM ghcr.io/jitsi/jvb:stable-11248-3

# Fly delivers UDP on the fly-global-services address and replies must be sent from it,
# so use it as the local side of ice4j's static mapping instead of the eth0 address.
USER root
RUN sed -i \
      's|^export LOCAL_ADDRESS=.*|export LOCAL_ADDRESS=$(getent hosts fly-global-services \| awk '"'"'{print $1; exit}'"'"')|' \
      /etc/s6-overlay/scripts/config \
 && grep -q '^export LOCAL_ADDRESS=$(getent hosts fly-global-services' /etc/s6-overlay/scripts/config

# Fly's init is PID 1, but s6-overlay refuses to start as non-root unless it is PID 1.
# Start as root, run /init as s6 in a new PID namespace (where it is PID 1, like the stock image),
# and forward SIGTERM/SIGINT to it so s6 shuts the services down cleanly. stdout/stderr are
# handed to s6 because nginx (web) reopens /dev/stdout by path, which fails on fly's root-owned stdout.
ENTRYPOINT ["/bin/sh", "-c", "chown s6:s6 /proc/$$/fd/1 /proc/$$/fd/2 || true; unshare --pid --fork --mount-proc --kill-child=SIGTERM /command/s6-setuidgid s6 env HOME=/home/s6 /init & u=$!; trap 'kill -TERM $(cat /proc/$u/task/$u/children) 2>/dev/null' TERM INT; wait $u; rc=$?; while kill -0 $u 2>/dev/null; do wait $u; rc=$?; done; exit $rc"]
