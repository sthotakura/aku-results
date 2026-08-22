# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this repo is

A pipeline that scrapes AKU (Acharya Nagarjuna University-affiliated exam portal) LLB exam results one
register number at a time, parses the raw ASP.NET result pages into structured data, and publishes a
single static HTML page that lets students search their own result and browse class-wide rankings/stats.

There is no build system, package manager, or test suite — this is PowerShell + a hand-written static
HTML/CSS/JS page, run manually and committed as output.

Currently only semester 1 results are live/published. **See `SEM2_PLAN.md`** for the full plan — already
agreed with the user — for extending this to semester 2 and beyond once AKU publishes them.

## Pipeline / data flow

1. **`Get-AKUResult.ps1`** — fetches one student's result page from `https://pg.akuexams.com/Student_Results.aspx`
   via a raw ASP.NET WebForms POST (`__VIEWSTATE`, `__EVENTVALIDATION`, etc. are hardcoded from a captured
   request). Saves the raw ASP.NET AJAX delta response to an `.html` file. Because `__VIEWSTATE`/
   `__EVENTVALIDATION` are session-specific and expire, this script's hardcoded values need to be
   re-captured from a fresh browser request before reuse — it's a one-off/manual tool, not something to
   run as-is for a different register number or session. (An attempt to make this self-refresh its own
   tokens via an extra GET+postback ran into an unresolved ASP.NET event-validation error — see
   `SEM2_PLAN.md`'s "Tried and reverted" section before trying that again.)
2. **`results/semN/*.html`** — one raw scraped page per register number per semester (e.g. `results/sem1/`),
   filename = register number, collected by running the fetch step repeatedly. These are the AJAX
   partial-postback payload format (pipe-delimited framing wrapping HTML), not full HTML documents —
   parsing must account for that.
3. **`Extract-AKUResults.ps1`** — batch-parses every file in a semester's results folder (via regex against
   known `<span id="ContentPlaceHolder1_...">` fields and result-table `<tr>` rows, not an HTML parser),
   and writes `results-semN.csv` with one row per student and one column per paper slot
   (`Paper Code N / Subject N`), plus `SGPA`/`CGPA2`/`CGPA3` columns (the latter two are blank until a
   student has 2+/3+ semesters of results — see `SEM2_PLAN.md` for why these matter). Run as:
   ```powershell
   .\Extract-AKUResults.ps1 -Semester 1
   # or explicitly:
   .\Extract-AKUResults.ps1 -InputFolder .\results\sem1 -OutputCsv .\results-sem1.csv
   ```
4. **`results-semN.csv`** / **`aku-results-I-sem.xlsx`** — the tabular output of step 3; the xlsx is a manual
   export/copy of the semester-1 CSV for spreadsheet users. Note: the committed `results-sem1.csv` doesn't
   exactly match what re-running the current extractor produces (simplified cell values vs. the script's
   fuller labeled format) — a pre-existing drift, see `SEM2_PLAN.md`.
5. **`index.html`** — the published artifact. Fully self-contained (no external JS/CSS files, no fetch
   calls): student records are embedded as a single inline JS array (`const STUDENTS = [...]` around
   line 297), alongside `CLASS_AVG` and `PAPERS` constant tables. This means **regenerating results
   requires re-deriving the `STUDENTS` JS array from `results.csv` and re-embedding it in `index.html`**
   — there's no separate build step that does this automatically today. Editing `index.html` means
   editing a large, mostly-minified single-line data block plus a plain-JS UI (search by reg no,
   sortable rankings table, per-subject grade distributions, tabs) — search for the named `function`s
   (`doSearch`, `renderCard`, `renderTable`, `sortData`, `initSubjects`, `initDist`, etc.) rather than
   trying to read the file top-to-bottom, and use Grep instead of Read on this file (long embedded-data
   lines exceed normal read limits).

### Rank / percentile fields on each student record

Each passed student's `STUDENTS` entry carries precomputed `rank` and `percentile` fields (failed/absent
students get `rank: null, percentile: null` and are excluded from ranking entirely — not ranked last).
These are **not** derived at page-load time by the UI JS; they must be computed when the `STUDENTS` array
is generated and baked into the data:

- **Rank** — dense ranking over passed students sorted by `sgpa` descending: students tied on SGPA get the
  *same* rank, and the next distinct (lower) SGPA gets the very next integer rank — no gaps (e.g. a 3-way
  tie at rank 7 is followed by rank 8, not 10). Formula: `rank(s) = 1 + count(distinct sgpa values among
  passed students that are > s.sgpa)`. Because of this, the max rank equals the number of *distinct* SGPA
  values, not the number of passed students.
- **Percentile** — based on how many individual students were beaten, not on rank/tier position, so it
  stays meaningful independent of the ranking scheme above:
  `percentile(s) = round(((n - count(passed students with sgpa > s.sgpa)) / n) * 100, 1)`, where `n` =
  total passed-student count.
- The "Class Rank" card in the UI (`renderCard()` in `index.html`) shows `#rank / n` where `n` is the total
  passed-student count — note this denominator is student count, not the max attainable rank (which is
  the distinct-SGPA-tier count), since dense ranking means rank position no longer maps 1:1 to students.

If `results.csv` is regenerated, these fields need to be recomputed with the same formulas before
re-embedding the array in `index.html`.

## Working with this repo

- No install/build/test/lint commands exist. Verify changes to `index.html` by opening it directly in a
  browser (it's a static file, no server needed).
- Verify PowerShell script changes by running them against the existing `results/sem1/` folder and diffing
  `results-sem1.csv`.
- Student data (names, register numbers, marks) is real personal data scraped from a university portal —
  treat `results/`, `results-sem1.csv`, and `aku-results-I-sem.xlsx` as sensitive; don't publish or transmit
  them beyond this repo's existing purpose.
