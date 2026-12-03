# GitHub Pages from a Workflow

Rules for moving a site from a branch source to a workflow deployment. Read
before the switch.

- **Switch the source before the first workflow deployment, and let the last
  branch build finish:** a push made before the switch still starts a
  `pages-build-deployment` run, which deploys after it, and the site keeps
  serving its last deployment in between (both observed on GitHub.com in
  December 2026; `gh run list --workflow pages-build-deployment` shows the run).
  Push the commit that deploys once that run has completed, so that the
  workflow's deployment is the last one.
- **Keep the built site on the branch until the first workflow deployment is
  verified:** setting the source back to the branch is the rollback.
- **A project site keeps its address under the account's custom domain:** the
  custom domain of a user or organization site applies to every project site of
  the account that sets none and is not privately published (GitHub Pages
  documentation, "About custom domains and GitHub Pages"), and that page ties it
  to no publishing source.
