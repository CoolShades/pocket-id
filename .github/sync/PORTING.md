# Porting the dynamic-background feature onto a new upstream release

Read this before resolving a conflict or fixing the verify gate. It is the map of
where the fork's feature hooks into upstream, and the rules learned from the v2 → v3
port (2026-12-12). Keep it current: when a port teaches something new, add it here.

## What the feature is

One commit on top of upstream: an animated flow-field background that replaces the
sign-in photo, configured by an admin. Everything else is upstream's and must survive
byte-for-byte.

| Piece | Where (v3.0.0) | Hooks into upstream via |
|---|---|---|
| Animation (own files) | `frontend/src/lib/components/dynamic-background/{dynamic-background.svelte,themes.ts,worker.ts}` | nothing: self-contained, copy as is |
| Config fields | `backend/internal/appconfig/model.go` (8 `DynamicBackground*` fields + defaults) | the AppConfig struct and its defaults function |
| Update DTO | `backend/internal/appconfig/dto.go` (8 fields, **trailing block**) | `AppConfigUpdateDto` |
| Range checks | `backend/internal/appconfig/service.go` `validateDynamicBackground` | one call in `UpdateAppConfig` |
| Test fixture | `backend/internal/middleware/error_handler_test.go` | the full `AppConfigUpdateDto` literal must carry the 8 required fields |
| TS type | `frontend/src/lib/types/application-configuration.type.ts` | the `AppConfig` type |
| i18n | `frontend/messages/en.json` (13 keys, appended at the end) | only en.json; other locales fall back |
| Settings page | `routes/settings/admin/application-configuration/categories.ts` + `[category]/+page.svelte` (tab + `{:else if}` branch) + `forms/app-config-dynamic-background-form.svelte` | the category list and the form switch |
| Sign-in page | `frontend/src/lib/components/login-wrapper.svelte` | renders in the photo's box; `photo` is true when it is on |
| e2e | `packages/tests/specs/application-configuration.spec.ts` (appended describe block) | admin API `/api/admin/application-configuration` |

Field names, JSON keys, env names (`DYNAMIC_BACKGROUND_*`), defaults
(`false, Neon, 0.0376, 2.36, 0.015, 8, 0.355, 236`) and validation ranges are a
contract with stored data: never rename or change them while porting.

## Rules

1. **Upstream wins.** Keep every upstream line. Re-apply the feature on top, in
   upstream's new style. If upstream restructured something, move the feature to the
   new structure; do not restore the old structure.
2. **Find where a file went before writing anything.** A conflict on a file that
   upstream deleted has *no markers* (git status: `deleted by us` / `DU`). The code
   almost always moved. Find it:
   `git log --oneline --diff-filter=DR --name-status <old>..<new> -- <path>`, or
   `git grep -n <a symbol the feature touched> HEAD`. Port the feature's hunk into the
   new file and leave the old path deleted. Do **not** recreate a deleted file.
3. **Copy the newest sibling, not the old version.** For the settings form, open an
   upstream form in the same folder (for example `app-config-signin-form.svelte`) and
   copy its imports, form helpers, card/row components and icon set. In v3 that means
   `@pocket-id/ui/*` components, `SettingsCard` + `SettingRow`, `createForm` +
   `pickSchemaValues` + `trackFormChanges`, and `~icons/solar/*` icons (Lucide is gone).
   Check that an icon exists:
   `ls node_modules/@iconify-json/solar` or `git grep -n "~icons/solar/<name>"`.
4. **Append, don't interleave.** New struct fields go in a trailing block after a blank
   line, so gofmt aligns them on their own and doesn't realign upstream's lines. New i18n
   keys go at the end of en.json. New list entries go last.
5. **Upstream tests that build a complete valid DTO need the fork's fields.** If a test
   fails with `dynamicBackground... is required`, add the 8 fields (the defaults above)
   to that literal; don't make the fields optional.
6. **Never touch** `go.mod`, `go.sum`, `pnpm-lock.yaml`, `charts/`, or any file the
   feature doesn't own (see the table). Run formatters on the files you changed only
   (`pnpm exec vp fmt <file>` or `gofmt -w <file>`). A repo-wide format rewrites
   unrelated upstream files.
7. **Generated code errors are not real.** svelte-check reports hundreds of
   `Cannot find module '#lib/paraglide/...'` until the frontend has been built once. Run
   `pnpm -C frontend run build` before `pnpm -C frontend run check`.
8. **Motion:** the sign-in animation must respect upstream's reduced-motion switch (v3:
   `reducedMotion.current` from `#lib/components/appearance/appearance.svelte.ts`) and
   fall back to the photo when OffscreenCanvas is missing.
9. **Done means the gate passes.** Finish by running `.github/sync/verify.sh`. If you
   can't make it pass, stop and list what is left. Don't weaken a test or delete a check.

## Major versions

A new major is not automatic: the sync opens an issue and waits for the owner.
After approval, the port is the same procedure with more rule 2 and rule 3 work.
The v2 → v3 diff (moved DTO, per-category settings routes, a new UI package, new icon
set, new test location, distroless image) is a worked example: `git show <v3 feature
commit>`.
