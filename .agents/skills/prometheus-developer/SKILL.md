---
name: prometheus-developer
description: >-
  Develop and debug Prometheus alerting rules, the PromQL behind them, and the
  Alertmanager templates and routes that deliver them. Use when writing,
  reviewing, or debugging an alert rule, a `for` clause, an alert expression, an
  exporter metric such as `node_systemd_unit_state`, a promtool rule unit test,
  or an alert that never fires or flaps, when verifying rules after a deploy or
  a reload, when a plan needs an alert for a systemd unit, a timer, or a probe,
  and when writing or testing an Alertmanager notification template, a
  receiver's message, or a route, or when alert messages are hard to read or
  fail to send.
license: MIT
---

# Prometheus Developer

Write alert rules that fire on the failure they are for, confirm that the
running server evaluates them, and send notifications that still report a
failure of their own path. Each rule below names a failure a plain state check
misses and the expression shape or the test that catches it.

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

## Holds and Gates

- **A hold starts over whenever an evaluation finds no sample:** a `for` clause
  counts continuous truth, and Prometheus marks a series stale as soon as a
  scrape stops returning it, so the hold restarts after a failed scrape and at
  every reboot, and a host that is up for less than the hold never fires. For a
  condition that is true by design right after a boot (a timestamp that a daily
  job has not refreshed yet), gate the rule on uptime instead
  (`and on (instance) time() - node_boot_time_seconds > <catch-up time>`), and
  state in the rule's documentation which hosts the gate leaves uncovered.

## Rule Unit Tests

- **Sample within the lookback when the rule has a hold:** a test series has no
  staleness marker unless it writes `stale`, so a sample stays visible for the
  lookback (five minutes by default) and an hourly `interval` leaves gaps in
  which the hold restarts: the alert never fires (observed with promtool 3.15,
  where the same cases fired once the `for` was removed).
- **Evaluate on both sides of every threshold:** a case that fires well past a
  threshold passes with a wrong constant too. Add an evaluation exactly at the
  threshold and one step past it, then run the cases against a copy of the rule
  with each constant moved: every copy must fail. In the expanding notation
  `_xN` is N missing samples and `axN` is N+1 samples, which decides where the
  first sample lands.

## Rules on a Running Server

- **A reloaded group reports `unknown` until its first evaluation:** a reload
  restarts only the groups whose definition changed, and a restarted group waits
  for its evaluation slot, up to one interval, before it evaluates: until then
  the rules API returns `health: unknown` for each of its rules (read in
  `rules/manager.go`, `rules/group.go`, and `rules/alerting.go` at 3.15.0).
  Verify a deployed rule with a bounded wait on its health, not with one read
  after the reload.

## Notifications

Read
[references/notification-templates.md](references/notification-templates.md)
before writing or testing an Alertmanager message template, or changing the
route of an alert about the notification path itself.
