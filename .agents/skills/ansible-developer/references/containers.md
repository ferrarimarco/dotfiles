# Containerized Service Configuration

Read before writing or debugging tasks that manage Compose projects or
containers, or a Compose file or its template.

- **Docker's restart policy never retries a failed start.** It covers a
  container that stayed up for ten seconds and later stopped. A start that fails
  leaves the container stopped until something runs `docker compose up` again. A
  bind source Docker cannot create fails the start: a path under an immutable
  mount point, or a bind declared with `create_host_path: false`. Otherwise
  Docker creates the directory and the container starts on the bare mount point.
- **Quotes in a Compose `environment:` list entry are literal.** Compose passes
  `- KEY="value"` to the container with the quotes included (list form is not
  shell syntax). When such a value keys something (a restic repository password,
  an encryption key), the form the first run used is locked in, and every other
  path that supplies the secret (a playbook, a one-off command) must reproduce
  the literal exactly; confirm which form the key accepts before building on
  either. New values use the map form (`KEY: value`) or an `env_file`, where the
  parser handles quoting.
- **Restart the container after templating a single bind-mounted file, never
  reload it.** The template replaces the file's inode while the container keeps
  the old one, so a hot-reload endpoint reloads stale content; verify the active
  config through the service's API.
