# 0001. Restructure within the bundled WeasyPrint CLI architecture

- **Status:** Accepted
- **Date:** 2026-12-29
- **Deciders:** @berthertogen (sole maintainer)
- **Decided via:** wayfinder map #89, verdict ticket #92 (grilling)
- **Amends:** none (first ADR)
- **Amended:** 2026-12-31. Scope v1 ships as a major release (v11.0.0) and includes the changes decided in #96, #97 and #98. The verdict is unchanged.
- **Amended:** 2027-01-01. "Docker image path" means a documented recipe on Microsoft's .NET image, not an image this project publishes (#100).
- **Amended:** 2027-01-01. Scope v1 includes the cleanups and API changes decided in #101. Item 1 now drops the shell instead of switching to `/bin/sh`.
- **Amended:** 2027-01-01. Item 2 matches two missing-fonts texts, chiseled images are listed as unsupported, and item 20 adds the required tests (#102).

## Context

Weasyprint.Wrapped bundles a standalone WeasyPrint CLI (PyInstaller-built, shipped as a zip asset packed into the NuGet package via `contentFiles/any/any`) and shells out to it per call (stdin/stdout). Map #89 asked whether this is still the best solution for HTML→PDF in .NET, with the verdict options keep / restructure / replace / hybrid.

Evidence gathered across the map:

- **#90 (alternatives survey):** no surveyed alternative passes the rendering-fidelity gate with less consumer friction. Chromium-based candidates fail `@page` structurally; QuestPDF has no HTML input; IronPDF adds $999+ licensing. Only WeasyPrint-itself (local bundle or HTTP service) passes.
- **#91 (current-approach assessment):** viable for its stated goal — zero-dependency HTML→PDF on Windows and glibc Linux. Open issues are friction-level, not existential. Size already cut 117→31 MB (zipped).
- **#92 (container experiments):**
  - The bundle is truly library-standalone: bundled pango/pangoft2/fontconfig/harfbuzz/freetype are self-contained and **cairo is not required at runtime** (renders fine in a clean `ubuntu:22.04` container with no system pango/cairo/gdk-pixbuf).
  - `test_on_linux.sh` over-installs (`libpango-1.0-0`, `libpangocairo-1.0-0`, `libgdk-pixbuf2.0-0` are unnecessary), masking the bundle's true requirements.
  - A fontless environment causes a hard **segfault (exit 139)** from Pango, not a clean error.
  - `Initialize()` hardcodes `/bin/bash` on Linux (`Printer.cs:89`), breaking on minimal images that ship `/bin/sh` only (e.g. Alpine) → exit 127.

## Decision

**Restructure** — keep the bundled-CLI architecture (per-call process, zip asset in `contentFiles`, stdin/stdout piping) and fix the consumer-friction items within it.

## Alternatives considered

- **Replace — rejected.** No alternative passes the fidelity gate with less consumer friction (#90). Replacing trades the project's core value (zero-dependency, high-fidelity HTML→PDF) for nothing.
- **Hybrid (WeasyPrint as an HTTP service) — rejected for now.** The per-call process model stays (stance Q4 below); #40 (Azure Functions) becomes the measurement task feeding a later revisit, not a reason to re-architect now.
- **Keep as-is — rejected.** The stances below commit to concrete fixes; doing nothing contradicts them.

## Criteria scoring (priority order from map #89)

| Criterion | Bundled CLI (current) | Best alternative | Notes |
|---|---|---|---|
| 1. Consumer friction | Good **after restructure** | varies | Zero external installs today; restructure removes the remaining traps (`/bin/bash`, fonts, packages.config, misleading README) |
| 2. Rendering fidelity (**gate**) | Pass | fails or equal | Only WeasyPrint passes (#90) |
| 3. Artifact size / footprint | Acceptable: 31 MB zip, ~105 MB unpacked (Linux); 30.7 MB zip, ~64 MB unpacked (Windows, v10.1.1) | — | Windows asset size is a separate follow-up (#93) |
| 4. Cross-platform reach | Windows + glibc Linux, **documented** | — | Alpine: documented limitation + Docker recipe (#88, #100); musl target out of scope |
| 5. Licensing / cost | Pass (WeasyPrint BSD-3; fonts from host) | IronPDF $999+ | No new licensing introduced |
| 6. Maintainer burden | Pass (pipeline stable; test script corrected by scope v1) | — | Release pipeline untouched by this decision |

## Stances recorded (grilling #92, Q1–Q4)

1. **Platform:** glibc-only support, documented; Alpine users get the Docker image path: switch to Microsoft's Debian/Ubuntu-based .NET image and install `fontconfig` + `fonts-dejavu-core`. Microsoft's chiseled images are unsupported, because they lack `libz` (#102). This project publishes no images (#100); `Initialize()` no longer needs a shell (#101). Musl target: out of scope.
2. **packages.config:** documented limitation + clear error hint (switch to PackageReference or place the zips manually); embedded assets: out of scope.
3. **Fonts:** document the host-font requirement + report a clear error in fontless environments (currently a segfault, exit 139); bundle fonts only if the bug class persists after that.
4. **Process model:** per-call stays; #40 measures Azure Functions viability and feeds a later revisit.

## Scope v1 (implementation)

1. `Initialize()` starts no shell: it calls the system's `chmod` function directly, for the main executable only. Linux-only code path. [→ #88, #101]
2. Missing fonts: when a print fails and WeasyPrint reports that no fonts are configured or that fontconfig cannot load its configuration (#102), return a failed print whose `Messages` start with a clear "install fontconfig + fonts" text (#96). No up-front check and no exception; **Linux-gated** — Windows always ships fonts and must be unaffected. [→ #88]
3. packages.config missing-zip error hint + README section (cross-platform). [→ #84]
4. README corrections (cross-platform): 31 MB size (not 26), glibc ≥ 2.35 requirement, Alpine and chiseled images unsupported, a "Running in Docker" section with the full recipe and the retired images (#100), font requirement, Windows "no deps beyond the exe" + supported versions (verify minimum OS from the PE header at implementation time). [→ #88, #84]
5. Fix `test_on_linux.sh`: install only `fontconfig` + `fonts-dejavu-core`; the current pango/cairo/gdk-pixbuf installs are unnecessary and mask true requirements.
6. Document the working-folder override for read-only filesystems (platform-neutral).

Added 2026-12-31 (cross-platform, breaking):

7. `HasError` means the CLI exited non-zero, and `Error` is renamed to `Messages`. [→ #96]
8. Relative paths resolve against the caller's current directory, and links in a printed file resolve next to that file unless a base URL is set. [→ #97]
9. File printing takes `FileInfo`; additional parameters become a collection with one escaped argument per item. [→ #97]
10. Release notes with a migration section, calling out the changes that still compile.
11. `Initialize()` is safe for any number of instances and processes sharing a working folder. Each version gets its own subfolder, put in place by a rename once complete and never changed afterwards. [→ #98]
12. The library never deletes old versions, because another process may still print from them; the readme explains when they can be removed. Only its own abandoned temporary folders are cleaned up. [→ #98]
13. An already initialized folder is never written to, so it can be prepared ahead of time and used read-only. [→ #98, #40]
14. `Initialize()` stays an explicit step. Printing without it, or a finished folder that lost its executable, throws an `InitializeException` that says what to do. [→ #98]

Added 2027-01-01 (cross-platform, items 15 and 16 breaking) [→ #101]:

15. `PrinterOptions` (`AssetsFolder`, `WorkingFolder`, `BaseUrl`) replaces `ConfigurationProvider`.
16. `PrintBaseResult` becomes `CommandResultBase`, shared with `VersionResult`, and the `InitializeException` constructor that exposes a CliWrap type is removed.
17. A print can write straight to a stream the caller supplies, and `Version()` can be cancelled.
18. `IPrinter` is added for mocking and dependency injection. It may gain methods in minor releases.
19. Internal: CLI output is collected once, `Printer` is split into printer, bundle and CLI runner, and the project file and package metadata are tidied.
20. Each change ships with its tests: mostly against a stand-in executable on Windows and Linux, a small set against the real bundle, and one container without fonts. [→ #102]

**Explicitly out of scope:** musl target, embedded assets, bundled fonts, service mode.

## Windows

Windows stays a supported, verified platform (primary build platform: `build-on-windows.ps1`, CI `windows-latest`). The restructure must not regress it: scope items 1 and 5 are Linux-only; items 2, 3, 4 and 6–20 are cross-platform with item 2 Linux-gated. Item 8 starts the CLI from the caller's folder, which has not been tried on Windows yet; neither has the rename in item 11. Windows CI (`dotnet test` on the windows runner against the downloaded asset) must stay green. The Windows build/release pipeline is untouched. The Windows asset size (30.7 MB zip, ~64 MB unpacked, 7.4 MB `weasyprint.exe` in v10.1.1) is acknowledged as a follow-up investigation (#93), not part of this decision.

## Consequences

- Scope v1 ships as one major release, v11.0.0, so consumers migrate once. Most old call shapes stop compiling; the behaviour changes that still compile are in the release notes; #88/#84/#40/#47 stay open as the implementation/measurement work items, linked to this ADR.
- The README becomes the single source of truth for platform requirements.
- `test_on_linux.sh` stops masking requirements; CI reflects what consumers actually need.
- Azure Functions support (#40) remains unresolved by measurement, not by architecture.
- Windows asset size minimization is tracked separately (#93).