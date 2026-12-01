# Gemini Guarder for Antigravity 0.1.2

Selection quote/new-chat actions use matching visible host controls or explicit clipboard fallback. Selection whitespace is preserved. Automatic normal-startup recovery is restored for verified host windows aged 7¨C90 seconds, retaining identity and command-line safety checks. Setup does not force recovery of older windows. Stable user-data directories and desktop launcher are retained.

## Audit and tests
Reviewed all five pre-existing dirty source files. Corrected the initial 0.1.2 regression that disabled authorized automatic recovery. Node syntax checks and PowerShell parser checks passed. Dictionary validation: 326 entries. Isolated regression tests passed for native selection dispatch, stale/ambiguous fallback, whitespace, vocabulary persistence, size limits, revision conflicts, and automatic recovery safeguards.

## Install verification
Inno Setup compiled successfully. Silent default-path installation with /NOACTIVATE succeeded; payload hashes matched working sources. Desktop shortcut read back through COM and points to installed install.ps1. Activation was deliberately skipped to preserve the current host window. Existing data directories are outside the installation payload and are not deleted by upgrade.

## Privacy and limitations
Release payload is allowlisted repository runtime files, with no local configuration, credentials, browser profiles, logs or vocabulary data. Credential/private-path pattern scan found no matches. Runtime is JavaScript/PowerShell and requires Node.js 22+; it does not bundle Node. Python/Android packaging is not applicable.
Live UI verification of the correction is unavailable because Antigravity is not running. Visual appearance and live attachment are not verified for this release. No Codex files were changed.
