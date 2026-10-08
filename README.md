# mac-win-gaming (working name)

Free, open "Proton for Mac": native macOS Steam + free Wine engine (WineHQ/Gcenx), DXMT, optional user-imported D3DMetal, lsteamclient bridge. No CrossOver.

Plan: ~/.claude/plans/elegant-hopping-fog.md

## Layout
- `re/artifacts/` — read-only copies of NotProton 1.1.1, patched Steam.app, NotProton support/cache dirs, steam.cfg files, Valve's original Steam launcher package. Hashes in `re/MANIFEST.sha256` (verify: `cd re/artifacts && shasum -a 256 -c ../MANIFEST.sha256`).
- `re/src/` — upstream sources: NotProton (GPL-3), forks leonseemann (WineHQ+DXMT), Maxyme `standalone-steam-gptk4`.
- `spec/` — behavior specs (launch chain, Steam contract, engine).
- `src/`, `profiles/`, `docs/` — our build.

## Guardrails
No CrossOver components. No license mechanisms analyzed or touched. D3DMetal user-imported only. lsteamclient built locally, never shipped. Project is GPL-3 if NotProton code is reused.
