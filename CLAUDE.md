# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this repo is

A pipeline that scrapes AKU (Acharya Nagarjuna University-affiliated exam portal) LLB exam results one
register number at a time, parses the raw ASP.NET result pages into structured data, and publishes a
single static HTML page that lets students search their own result and browse class-wide rankings/stats.

There is no package manager or test suite. Sem-1 scraping is PowerShell (a hand-captured ASP.NET
WebForms POST). Sem-2 scraping is Node + Playwright (drives a real browser, no token-capture needed).
`index.html` is a hand-written static HTML/CSS/JS page, regenerated via committed Node build scripts
and committed as output.

Both semester 1 and semester 2 results are live/published (`index.html` shows a cumulative CGPA view
across both). **See `SEM2_PLAN.md`** for the design history/decisions behind the sem-2 rollout — it's a
historical planning doc now, not a TODO list.

## Pipeline / data flow

**Semester 1** (`results/sem1/`, `results-sem1.csv`):
1. **`Get-AKUResult.ps1`** — fetches one student's result page via a raw ASP.NET WebForms POST
   (`__VIEWSTATE`, `__EVENTVALIDATION`, etc. hardcoded from a captured browser request). Session-specific
   tokens expire, so this is a one-off/manual tool — re-capture from a fresh browser request before reuse.
   Saves the raw AJAX delta response (pipe-delimited framing wrapping HTML, not a full HTML document) to
   `results/sem1/<regno>.html`.

**Semester 2** (`results/sem2/`, `results-sem2.csv`) — and the template for semester 3+:
1. **`scrape-sem2.mjs`** (Node + Playwright, `npm install` then `npx playwright install chromium` once)
   — drives a real headless browser against `https://pg.akuexams.com/Student_Results.aspx` per register
   number (read from `results-sem1.csv` column 1). This avoids the sem-1 script's VIEWSTATE-capture
   brittleness entirely: the browser handles all ASP.NET postback state itself. Key quirk discovered
   while building this: the semester `<select>` (`ddlSem`) starts with only a placeholder option — typing
   the reg no and blurring the field fires its own postback that's what actually populates the dropdown
   with valid semester values; only after that can semester 2 be selected. Run: `npm run scrape:sem2` (or
   `node scrape-sem2.mjs --limit N --headed` for a small visual smoke test first). Skips reg nos that
   already have a saved file, so it's safely resumable. Reg nos with no name in `results-sem1.csv` (dead/
   unregistered numbers) reliably fail to fetch — that's expected, not a bug; the script logs them as
   failures without dying.
2. Run `.\Extract-AKUResults.ps1 -Semester 2` same as sem 1 (see below) to produce `results-sem2.csv`.

Both semesters converge on:
3. **`Extract-AKUResults.ps1`** — batch-parses every file in a semester's results folder (via regex against
   known `<span id="ContentPlaceHolder1_...">` fields and result-table `<tr>` rows, not an HTML parser),
   and writes `results-semN.csv` with one row per student and one column per paper slot
   (`Paper Code N / Subject N`), plus `SGPA`/`CGPA2`/`CGPA3` columns. Confirmed once real sem-2 data
   existed: `CGPA2` comes back blank from AKU's portal even for students with 2 semesters of results, so
   `index.html`'s cumulative CGPA is **computed** (see below), not read from this field. Run as:
   ```powershell
   .\Extract-AKUResults.ps1 -Semester 2
   # or explicitly:
   .\Extract-AKUResults.ps1 -InputFolder .\results\sem2 -OutputCsv .\results-sem2.csv
   ```
4. **`build-index-data.mjs`** (Node) — reads `results-sem1.csv` + `results-sem2.csv`, merges them per
   student into the `index.html` data shape (see below), computes cumulative CGPA/rank/percentile, and
   writes `index-data.json` (gitignored, intermediate/regeneratable — not committed).
5. **`apply-index-data.mjs`** (Node) — splices `index-data.json`'s `STUDENTS`/`CLASS_AVG`/`PAPERS` into
   `index.html`'s three `const` lines via regex (not hardcoded line numbers, since the file's line numbers
   shift release to release). Idempotent: re-running with unchanged data reproduces a byte-identical file.
   Run both together: `node build-index-data.mjs && node apply-index-data.mjs`.
6. **`index.html`** — the published artifact. Fully self-contained (no external JS/CSS files, no fetch
   calls): student records are embedded as a single inline JS array (`const STUDENTS=[...]`), alongside
   `CLASS_AVG` and `PAPERS` — both now keyed by semester number (`PAPERS[1]`, `PAPERS[2]`, `CLASS_AVG[1]`,
   `CLASS_AVG[2]`), since subject codes/names differ each semester. Editing `index.html` means editing a
   large, mostly-minified single-line data block plus a plain-JS UI (search by reg no, sortable cumulative
   rankings table, per-semester subject grade distributions, per-semester SGPA distributions, tabs) —
   search for the named `function`s (`doSearch`, `renderCard`, `renderTable`, `sortData`, `initSubjects`,
   `initDist`, etc.) rather than trying to read the file top-to-bottom, and use Grep instead of Read on
   this file (long embedded-data lines exceed normal read limits).
- **`results-semN.csv`** / **`aku-results-I-sem.xlsx`** — the xlsx is a manual export/copy of the
  semester-1 CSV for spreadsheet users, not regenerated automatically. Note: the committed
  `results-sem1.csv` doesn't exactly match what re-running the current extractor produces on that
  semester's cell-format style (simplified cell values vs. the script's fuller labeled format) — a
  pre-existing drift, harmless since `build-index-data.mjs` parses both formats explicitly.

### `STUDENTS` record shape (per student)

```js
{
  reg_no, name,
  semesters: {
    1: { papers: {"3LLB101": {marks, grade, result, absent}, ...}, remarks: 'PASS', sgpa: 7.58 },
    2: { papers: {...}, remarks: 'PASS', sgpa: 5.84 }   // absent if that semester's data doesn't exist
  },
  cgpa: 6.71,       // null unless the student PASSED every semester present — see below
  rank: 17,         // dense rank by cgpa among students with cgpa !== null; null otherwise
  percentile: 89.1  // null otherwise
}
```

**Cumulative CGPA/rank/percentile only cover students who cleared *every* semester they have data for**
(confirmed user decision once real sem-2 data showed a real mixed cohort: of 255 named students, 193
cleared both, 41 passed sem 1 only, 7 passed sem 2 only/cleared a backlog, 14 failed both). Students who
passed only some semesters get `cgpa: null, rank: null, percentile: null` and are excluded from the
cumulative Class Rankings tab entirely — same "excluded, not ranked last" treatment failed/absent students
already got under the old sem-1-only model — but their card still shows whichever semester(s) they have,
stacked newest-first, with real per-semester SGPA/remarks. This mirrors and generalizes the original
sem-1-only formulas (still applied here, just over the CGPA-qualified pool instead of per-semester SGPA):

- **Rank** — dense ranking over the CGPA-qualified pool sorted by `cgpa` descending: ties get the same
  rank, the next distinct (lower) `cgpa` gets the next integer rank, no gaps. Formula:
  `rank(s) = 1 + count(distinct cgpa values in the pool that are > s.cgpa)`.
- **Percentile** — `percentile(s) = round(((n - count(pool members with cgpa > s.cgpa)) / n) * 100, 1)`,
  where `n` = pool size.
- The "Class Rank" card shows `#rank / n` where `n` is the pool size (students who cleared every semester
  present), not the max attainable rank (the distinct-cgpa-tier count) and not the total student count.

If either semester's CSV is regenerated, re-run `build-index-data.mjs` + `apply-index-data.mjs` rather
than hand-editing — they recompute all of the above from scratch.

## Working with this repo

- No lint/test commands exist. Verify changes to `index.html` by opening it directly in a browser (it's a
  static file, no server needed) — or drive it headlessly with Playwright (already a dependency here) for
  quick regression checks (search a known reg no, check stats, check sorting/filtering).
- Verify PowerShell script changes by running them against the existing `results/semN/` folder and diffing
  `results-semN.csv`.
- `npm install` + `npx playwright install chromium` once before running `scrape-sem2.mjs` (or any future
  semester's Playwright scraper) — chromium isn't committed, it downloads to the user's Playwright cache.
- Student data (names, register numbers, marks) is real personal data scraped from a university portal —
  treat `results/`, `results-sem*.csv`, and `aku-results-I-sem.xlsx` as sensitive; don't publish or
  transmit them beyond this repo's existing purpose.
