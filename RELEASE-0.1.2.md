# Gemini Guarder for Antigravity 0.1.2

Selection quote/new-chat actions use matching visible host controls or explicit clipboard fallback. Selection whitespace is preserved. Recovery and window restart now require explicit opt-in; Setup no longer requests recovery. Stable user-data directories and desktop launcher are retained.

## Audit and tests
Reviewed all five pre-existing dirty source files. Fixed recovery-script and Setup opt-in gaps. Node syntax checks and PowerShell parser checks passed. Dictionary validation: 326 entries. Isolated regression tests passed for native selection dispatch, stale/ambiguous fallback, whitespace, vocabulary persistence, size limits, revision conflicts, and recovery opt-in.

## Install verification
Inno Setup compiled successfully. Silent default-path installation with /NOACTIVATE succeeded; payload hashes matched working sources. Desktop shortcut read back through COM and points to installed install.ps1. Activation was deliberately skipped to preserve the current host window. Existing data directories are outside the installation payload and are not deleted by upgrade.

## Privacy and limitations
Release payload is allowlisted repository runtime files, with no local configuration, credentials, browser profiles, logs or vocabulary data. Credential/private-path pattern scan found no matches. Runtime is JavaScript/PowerShell and requires Node.js 22+; it does not bundle Node. Python/Android packaging is not applicable.
Live UI verification was attempted but blocked by connection refused at the host loopback debugging port. Visual appearance and live attachment are not verified for this release. No Codex files were changed.
