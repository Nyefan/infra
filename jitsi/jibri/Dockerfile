FROM ghcr.io/jitsi/jibri:stable-11248-3

# Uploads finished recordings to Tigris (rclone ships in the base image).
COPY --chmod=0755 finalize.sh /usr/local/bin/finalize-recording.sh

# Fly's init is PID 1, but s6-overlay refuses to start as non-root unless it is PID 1.
# Start as root, run /init as s6 in a new PID namespace (where it is PID 1, like the stock image),
# and forward SIGTERM/SIGINT to it so s6 shuts the services down cleanly. stdout/stderr are
# handed to s6 because nginx (web) reopens /dev/stdout by path, which fails on fly's root-owned stdout.
USER root
ENTRYPOINT ["/bin/sh", "-c", "chown s6:s6 /proc/$$/fd/1 /proc/$$/fd/2 || true; chown s6:s6 /storage || exit 1; unshare --pid --fork --mount-proc --kill-child=SIGTERM /command/s6-setuidgid s6 env HOME=/home/s6 /init & u=$!; trap 'kill -TERM $(cat /proc/$u/task/$u/children) 2>/dev/null' TERM INT; wait $u; rc=$?; while kill -0 $u 2>/dev/null; do wait $u; rc=$?; done; exit $rc"]
