# Plan: Adding Semester 2 (and beyond) results

Written 2026-08-22, ahead of AKU publishing LLB Semester 2 results (expected ~2-3 weeks out).
Resurrect this file when that happens — it captures the design decisions already made plus the
concrete steps to execute, so the multi-semester work doesn't need to be re-derived from scratch.

## What's already done (prep work, doesn't depend on sem 2 data existing)

- `results/` renamed to `results/sem1/`, `results.csv` renamed to `results-sem1.csv` (git history
  preserved via `git mv`).
- `Extract-AKUResults.ps1` now takes a `-Semester` parameter (default `"1"`) and derives
  `-InputFolder .\results\sem$Semester` / `-OutputCsv .\results-sem$Semester.csv` if not given
  explicitly. So for sem 2: `.\Extract-AKUResults.ps1 -Semester 2` once `results/sem2/*.html` exists.
- `Extract-AKUResults.ps1` now also extracts `ContentPlaceHolder1_CGPA2` and `ContentPlaceHolder1_CGPA3`
  into `CGPA2`/`CGPA3` CSV columns. **Why this matters:** the raw scraped sem-1 HTML already contains
  these two spans, currently empty and `hidden="hidden"` — AKU's own portal appears to pre-render slots
  for a 2nd/3rd-semester cumulative CGPA. If `CGPA2` comes back populated once sem 2 is scraped, **use
  that as the authoritative cumulative CGPA** rather than computing our own (e.g. straight-averaging
  SGPAs) — it's the university's own figure. Only fall back to a computed average if the field turns out
  blank/unreliable once real data is in hand.
- `Get-AKUResult.ps1` was **not** changed — see "Tried and reverted" below.

## Tried and reverted: automating the AKU fetch

Attempted to remove the need to manually re-capture `__VIEWSTATE`/`__EVENTVALIDATION` from a browser
every session (the current script hardcodes single-use tokens captured once, which is why it's brittle).
Tried a GET-then-POST flow that scrapes fresh tokens from a live page load. That alone 500'd with
"Invalid postback or callback argument" — AKU's semester `<select>` fires its own async postback
(`__EVENTTARGET=ddlSem`) that appears to be what actually registers the chosen semester value for
event validation, so a second attempt added that intermediate postback. It *still* 500'd on the
dropdown postback itself, even using tokens freshly scraped moments earlier from the same session/cookie
jar — meaning there's some other server-side nuance (possibly control-state tied to something not
visible in the static markup) that would need inspecting real browser devtools traffic to figure out.

**Decision (user call): don't keep debugging this blind.** When sem 2 is actually out, do what worked
for sem 1: open the results page in a browser, submit one real lookup for semester 2, copy the
`__VIEWSTATE`/`__VIEWSTATEGENERATOR`/`__EVENTVALIDATION` values and full request shape from devtools'
Network tab, and hardcode them into `Get-AKUResult.ps1` (or a `-Semester 2` copy of it) the same way the
sem-1 version already does. Tokens are single-session anyway, so this has to be redone by hand each
scraping session regardless — automating the *token capture* wasn't going to remove that requirement,
only the (unsolved) event-validation issue was standing in the way of even that.
`Get-AKUResult.ps1` is reverted to its original, working, hardcoded-token form. Update its
`__VIEWSTATE`/`__VIEWSTATEGENERATOR`/`__EVENTVALIDATION`/body values from the fresh capture when the
time comes — same procedure as originally used for sem 1.

## Known pre-existing drift (unrelated to this plan, just noting it)

The committed `results-sem1.csv` doesn't exactly match what the *current* `Extract-AKUResults.ps1`
would produce if re-run: the CSV's subject columns use simplified values (`"69/100 | B | P"`) and
real subject-name headers, while the script's own logic produces fuller labeled values
(`"3LLB101 / Law of Contracts-I | Marks: 69/100 | Grade: B | Result: P"`) under generic
`"Paper Code N / Subject N"` headers. The CSV was evidently hand-simplified at some point after
generation. Not touched as part of this plan — just don't be surprised if re-running the extractor
doesn't byte-for-byte match the committed CSV.

## Data model for `index.html` (not yet implemented — do this once sem 2 CSV exists)

Restructure each student record from today's flat shape to a semester map:

```js
{
  reg_no, name,
  semesters: {
    1: { papers: {...}, remarks: 'PASS', sgpa: 7.58 },
    2: { papers: {...}, remarks: 'PASS', sgpa: 8.10 }   // added when sem 2 lands
  },
  cgpa: 7.84,        // from CGPA2/CGPA3 CSV column once populated; else avg(available sgpas) as fallback
  rank: 12,          // cumulative dense rank by cgpa, same tie-handling as current per-sem rank
  percentile: 88.4   // same formula as today, just driven by cgpa-based rank instead of sgpa-based
}
```

`PAPERS` and `CLASS_AVG` constants also become per-semester maps (`PAPERS[1]`, `PAPERS[2]`, …) since
subject codes/names differ each semester.

## UI changes needed in `index.html` (not yet implemented)

Confirmed with the user:
- **Search stays as-is** (by reg no / name), but the result card must show **every semester the
  student has results for**, stacked, most recent first.
- **Class Rankings tab becomes cumulative** — ranked by `cgpa` across whatever semesters exist,
  not per-semester SGPA. Same dense-ranking + medal-icon treatment as today, just driven by CGPA.
- **Subject Analysis tab stays per-semester**, but repeats as multiple blocks, ordered descending
  (latest semester's subject breakdown first, older semesters below).
- **SGPA Distribution tab**: leaning toward keeping this per-semester (it's about grading spread within
  one exam sitting, not overall standing) — worth a quick gut-check once real sem-2 numbers exist, but
  not a blocking decision.

**Open question, deliberately deferred until real data exists:** how to rank students who've only
cleared sem 1 against students who've cleared sem 1 *and* 2 (e.g. backlog/fail cases) — a straight
average of whatever SGPAs are available could unfairly favor/penalize students with fewer semesters
if grading difficulty varies. Check whether AKU's own `CGPA2` figure already has an opinion on this
before inventing one.

## Step-by-step when sem 2 results are actually out

1. Capture a fresh `__VIEWSTATE`/`__EVENTVALIDATION`/etc. from a real browser lookup for semester 2
   (see "Tried and reverted" above), update `Get-AKUResult.ps1` (or a sem-2 copy) with them.
2. Scrape all register numbers into `results/sem2/*.html` (same reg-no list as sem 1, since it's the
   same cohort).
3. Run `.\Extract-AKUResults.ps1 -Semester 2` → produces `results-sem2.csv` (now including `CGPA2`).
4. Check whether `CGPA2` came back populated and matches expectations; decide real vs fallback CGPA
   source based on that.
5. Restructure `index.html`'s embedded data to the semester-map shape above, merging sem 1 + sem 2 CSVs
   per student. Recompute dense rank/percentile using cumulative CGPA (reuse the exact rank/percentile
   formulas already documented in `CLAUDE.md`, just swap the input from per-semester SGPA to cumulative
   CGPA).
6. Update the rendering JS (`renderCard`, `renderTable`, `initSubjects`, `initDist`, `PAPERS`/`CLASS_AVG`
   lookups) for the semester-map shape and the multi-semester stacked card.
7. Actually open the page in a browser and test: search a student with 2 semesters, check the stacked
   card, check cumulative rankings, check subject tabs show both semesters newest-first.
8. Update `CLAUDE.md`'s pipeline section to describe the now-real multi-semester flow (this doc was
   written speculatively; replace speculation with what actually happened).
