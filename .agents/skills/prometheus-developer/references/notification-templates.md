# Alertmanager Notification Templates

Rules for a receiver's message template and for the route of the alert that
reports failed notifications. The behavior was read in the source files named,
at Alertmanager 0.34: check them at the version in use.

- **Keep the alert on failed notifications off a custom template:** a template
  that fails to render fails every notification it renders, and so does one
  whose markup the receiving API rejects (the notifier returns the error and the
  retry stage counts it in `alertmanager_notifications_failed_total`), the alert
  on that counter included. Route that alert to a second receiver of the same
  destination that sets no message, so the template compiled into Alertmanager
  renders it. Prove it on a scratch instance with a template that fails at
  render time (a `tz` call with an unknown zone parses and fails later), a local
  stand-in for the receiving API, one ordinary alert, and the failure alert.
- **Render the template with `amtool template render` from the image in use:**
  `--template.glob` names the file, `--template.text` the expression the
  receiver's message holds, `--template.data` a JSON file of the notification
  data, and `--template.type=html` applies when the receiver escapes as HTML
  (the default parse mode of the Telegram receiver). Keep one data file per
  branch of the template (one alert, a group, resolved, firing with resolved)
  beside its expected text. The render proves the text, not that the receiving
  API accepts it: send a test alert through a live instance for that.
- **Bound what a group can render:** the Telegram receiver in HTML mode replaces
  a message over 4096 characters with an error text instead of truncating it
  (`notify/telegram/telegram.go`), so list a bounded number of alerts. The
  template functions (`template/template.go`) include no arithmetic: print "10
  of N shown" instead of a count of the rest.
- **Print local times through the zone of the process:** `.StartsAt.Local`
  follows the `TZ` variable of the Alertmanager process (Go's `time` package
  reads it), which keeps the zone out of the template; the image must ship the
  zone database, as `prom/alertmanager` does.
- **A test alert needs no end time:** `amtool alert add` without `--end`
  resolves after `resolve_timeout`, and the resolved notification follows. With
  `--end` alone the API sets the start to that end (`api/v2/api.go`), so the
  message shows a start in the future.
