# When a Live Service Misbehaves

Read when a service is running but behaves contrary to its configuration or its
network, when an application logs "Input/output error", or when a USB disk is
stuck in a reset loop:

- **The configuration on disk is not necessarily the configuration in effect.**
  Verify what the process actually loaded through its own API or status
  endpoints (active targets, runtime settings), never by reading files. A
  container that bind-mounts a single file keeps serving the old inode after the
  file is atomically replaced, so hot-reload endpoints "succeed" against stale
  content; only a container restart re-binds the file.
- **Suspect connection tracking after network topology changes.** Moving a
  container between published ports and host networking leaves conntrack entries
  that keep translating live flows to the old container address, which another
  container may inherit; continuous traffic (gossip, keepalives) refreshes the
  entries indefinitely. Get evidence with a packet capture
  (`tcpdump -ni any udp port <port>`: a hop onto a bridge interface betrays the
  stale translation), then delete the entries with `conntrack -D` or starve the
  flow for longer than the UDP stream timeout (120 seconds) by stopping the
  sender.
- **Cluster membership is not data flow.** A distributed system reporting
  healthy peers proves connectivity, not replication: verify with an end-to-end
  payload (a replicated record, a deduplicated notification) before declaring it
  healthy.
- **A recovery that ran many times without effect restarts the wrong layer.**
  List the layers between the check and the failure (the router's session, the
  CPE's forwarding plane, the optical link, the provider) and probe each on its
  own (link state, ARP to the device, discovery replies) before judging the
  recovery broken: a WAN check that keeps restarting PPPoE cannot reach a hung
  ONT whose Ethernet link stayed up.
- **"Input/output error" in an application log usually points below the
  application:** the backing device, or the server or session of a network
  mount. Read the kernel log for that mount first. A mounted filesystem keeps
  answering `df` and directory listings from cache after its disk has stopped
  responding, so those working is no evidence the disk is fine; a read that
  bypasses the page cache (`dd if=<file> iflag=direct`, or a read of the block
  device) settles it.
- **A USB disk stuck in a reset loop is the diagnosis; capture the evidence,
  then power it off.** After capturing the kernel log and a time-bounded
  `smartctl`, power the disk off before diagnosing anything else: repeated USB
  resets stall udev workers and the USB storage thread in uninterruptible wait,
  stranding sibling devices (`by-id` links) and triggering UAS command aborts on
  other disks on the same controller (including the root disk).
