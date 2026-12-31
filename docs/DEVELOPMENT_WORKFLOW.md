# Dishcrave development workflow

`main` is the permanent, current branch for this local workspace and the GitHub
repository. Complete and validate routine changes here, and keep completed
updates integrated into `origin/main` when publishing is authorized.

Use a short-lived feature branch when a larger change needs isolation. Review
and test its combined result with main, merge it through a pull request, then
remove the finished feature branch. Do not accumulate long-lived branches as
competing versions of the application, force-push main, or bypass repository
protections.

Before integrating work:

- Review the actual local changes; preserve unfinished or unpublished work.
- Run Flutter analysis and tests, plus relevant backend/security tests.
- Keep provider keys, local `.env` files, signing material, media and generated
  artifacts outside commits.
- Use a normal merge to preserve the existing application history. Verify the
  remote main commit after publishing.
- Keep an archive reference for unique local commits until their contents are
  deliberately reviewed or discarded; do not blindly merge obsolete launch
  settings or generated graph caches.

Branch changes do not automatically deploy Firebase services or rebuild an
installed iPhone application. Use the existing configured media service and Flutter
configuration for runtime testing. Private configuration stays local.
