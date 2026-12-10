# Fixture format `.varian/project.json` (Fase 3, task 14)

`project.json` di folder ini adalah artefak test, bukan file produksi di
root repo. File ini membuktikan bentuk v1 yang dibekukan spec Fase 3 §6.2:

- Ketujuh key atas: `schemaVersion`, `scope`, `subjectId`, `revision`,
  `updatedAt`, `value`, `extensions`.
- `schemaVersion = 1`; literal scope file adalah `project` (dipetakan ke
  `SettingsScope.projectView` di envelope terparse).
- `value` hanya memuat `name` dan `settings`; tidak ada secret/token/email
  atau daftar member di file tracked mana pun.
- Penulisan selalu kanonis (LF, indent 2, key terurut); fingerprint
  dihitung atas nilai terparse, bukan byte mentah.
- `.varian/.undo/` adalah journal mesin lokal dan masuk `.gitignore`;
  file proyek itu sendiri tetap tracked untuk diff-review git.

Versi skema berubah hanya lewat keputusan eksplisit; file dengan versi
lebih baru dari yang didukung build ditolak bernama (`unsupportedVersion`),
tidak pernah di-fallback.
