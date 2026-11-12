# Templating in YAML Scalars

Rules for `{{ }}` expressions that carry escapes or build lists, and for the
YAML scalar around them.

- An inline `{{ }}` expression gets its string literals as YAML left them, with
  no escape processing of its own, while a `.j2` file's Jinja decodes `\n` and
  `\t` (observed on ansible-core 2.21; check with a `debug` task on a sample).
  So a `join('\n')` in a folded (`>-`) or literal (`|`) scalar produces one line
  with a literal `\n` in it: write the scalar double-quoted so YAML performs the
  escape, or keep the separator in a variable defined with a double-quoted
  value. A backslash a filter must see (a regular expression group `\1`, a
  systemd escape `\x2d`) is written `'\\1'` in a double-quoted scalar; in a
  single-quoted scalar `"\\1"` arrives with both backslashes.
- **No quote characters around a `{{ }}` expression inside a folded block:** a
  whole-string scalar such as `"{{ expr }}"` is fine (YAML strips the quotes),
  but a `>-` block whose content starts and ends with `"` hands the quotes to
  Jinja, turning a list into its string representation so later list
  concatenation fails with "can only concatenate list (not ...) to list" (this
  is not a version change: ansible-core 2.17 fails the same way, and the literal
  re-evaluation that 2.19 removed only ever applied to unquoted results). Check
  a list-building fact with `{{ my_fact | type_debug }}` in a `debug` task right
  after the `set_fact` (`list`, not `str`).
