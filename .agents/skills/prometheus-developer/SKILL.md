---
name: prometheus-developer
description: >-
  Develop and debug Prometheus alerting rules and the PromQL behind them. Use
  when writing, reviewing, or debugging an alert rule, a `for` clause, an alert
  expression, an exporter metric such as `node_systemd_unit_state`, or an alert
  that never fires or flaps, and when a plan needs an alert for a systemd unit,
  a timer, or a probe.
license: MIT
---

# Prometheus Developer

Write alert rules that fire on the failure they are for. Each rule below names a
failure a plain state check misses and the expression shape that catches it.

## Alerts on systemd Units

- **A timer-driven unit tends to flap below an alert's hold:** a unit its timer
  restarts every few minutes is failed only between its exit and the next start,
  so a rule with a `for` clause longer than that interval usually never fires
  for it (check the interval against the `for` clause and the rule's evaluation
  interval). Cover such units with a range function over the interval, and keep
  the sustained-failure rule for a unit whose timer stopped.
- **Alert on the share of time in `activating` to catch a paced restart loop:**
  a unit whose `Restart=` pacing stays under the start rate limit never samples
  as `failed`. Average the node exporter's
  `node_systemd_unit_state{state="activating"}` (needs `--collector.systemd`)
  over a window longer than the longest legitimate start (a long
  `ExecStartPre=`, a `Type=notify` service waiting on a dependency), with the
  threshold above the share one such start reaches. Exclude `Type=oneshot` units
  (`type!="oneshot"`), which are `activating` for their whole run (a looping
  oneshot then goes unseen too), and the `user@.service` managers, which on
  systemd 247 and 252 were observed `activating` through logins; confirm with
  `systemctl status user@<uid>` on the version in use.
