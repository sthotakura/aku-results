import { readFileSync, writeFileSync } from "node:fs";

const SEM1_SUBJECTS = [
  { code: "3LLB101", short: "Contracts", name: "Law of Contracts-I" },
  { code: "3LLB102", short: "Family Law", name: "Family Law-I" },
  { code: "3LLB103", short: "Torts", name: "Law of Torts & Consumer Protection Law" },
  { code: "3LLB104", short: "Const. Law", name: "Constitutional Law-I" },
  { code: "3LLB105", short: "Env. Law", name: "Environmental Law" },
];

const SEM2_SUBJECTS = [
  { code: "3LLB201", short: "Contracts II", name: "Law of Contracts-II" },
  { code: "3LLB202", short: "Family Law II", name: "Family Law-II" },
  { code: "3LLB203", short: "BNS", name: "Bharatiya Nyaya Sanhita" },
  { code: "3LLB204", short: "Const. Law II", name: "Constitutional Law-II" },
  { code: "3LLB205", short: "Health Law", name: "Health Law" },
];

function parseCsv(path) {
  const lines = readFileSync(path, "utf8").split(/\r?\n/).filter(Boolean);
  return lines.map((line) => {
    const cells = [];
    let cur = "", inQ = false;
    for (const c of line) {
      if (c === '"') { inQ = !inQ; continue; }
      if (c === "," && !inQ) { cells.push(cur); cur = ""; continue; }
      cur += c;
    }
    cells.push(cur);
    return cells;
  });
}

function parseSem1Cell(cell) {
  // "69/100 | B | P"  or  "AB/100 | AB | AB"
  const [marksStr, grade, result] = cell.split("|").map((s) => s.trim());
  const absent = marksStr.startsWith("AB");
  const marks = absent ? null : parseInt(marksStr, 10);
  return { marks, grade, result, absent };
}

function parseSem2Cell(cell) {
  // "3LLB201 / Law of Contracts –II | Marks: 60/100 | Grade: B | Result: P"
  const parts = cell.split("|").map((s) => s.trim());
  const marksStr = parts[1].replace(/^Marks:\s*/, "");
  const grade = parts[2].replace(/^Grade:\s*/, "");
  const result = parts[3].replace(/^Result:\s*/, "");
  const absent = marksStr.startsWith("AB");
  const marks = absent ? null : parseInt(marksStr, 10);
  return { marks, grade, result, absent };
}

function loadSemester(path, subjects, parseCell) {
  const rows = parseCsv(path).slice(1).filter((r) => r[1]);
  const byReg = new Map();
  for (const r of rows) {
    const [regNo, name] = r;
    const papers = {};
    subjects.forEach((subj, i) => {
      papers[subj.code] = parseCell(r[2 + i]);
    });
    byReg.set(regNo, {
      name,
      papers,
      remarks: r[7],
      sgpa: r[8] ? parseFloat(r[8]) : null,
    });
  }
  return byReg;
}

const sem1 = loadSemester("results-sem1.csv", SEM1_SUBJECTS, parseSem1Cell);
const sem2 = loadSemester("results-sem2.csv", SEM2_SUBJECTS, parseSem2Cell);

const students = [];
for (const [regNo, s1] of sem1) {
  const s2 = sem2.get(regNo);
  const semesters = { 1: { papers: s1.papers, remarks: s1.remarks, sgpa: s1.sgpa } };
  if (s2) {
    semesters[2] = { papers: s2.papers, remarks: s2.remarks, sgpa: s2.sgpa };
  }
  const clearedBoth = s1.remarks === "PASS" && s2 && s2.remarks === "PASS" && s1.sgpa && s2.sgpa;
  const cgpa = clearedBoth ? Math.round(((s1.sgpa + s2.sgpa) / 2) * 100) / 100 : null;
  students.push({ reg_no: regNo, name: s1.name, semesters, cgpa, rank: null, percentile: null });
}

// Dense rank + percentile over the cumulative-CGPA pool only (students who cleared both semesters).
const withCgpa = students.filter((s) => s.cgpa !== null);
const n = withCgpa.length;
for (const s of withCgpa) {
  const higherCount = withCgpa.filter((x) => x.cgpa > s.cgpa).length;
  const higherDistinct = new Set(withCgpa.filter((x) => x.cgpa > s.cgpa).map((x) => x.cgpa)).size;
  s.rank = 1 + higherDistinct;
  s.percentile = Math.round(((n - higherCount) / n) * 1000) / 10;
}

// Per-semester dense rank + percentile (same formula, pool = that semester's PASS-with-SGPA students).
for (const semNum of [1, 2]) {
  const pool = students.filter((s) => {
    const sem = s.semesters[semNum];
    return sem && sem.remarks === "PASS" && sem.sgpa;
  });
  const poolN = pool.length;
  for (const s of pool) {
    const sem = s.semesters[semNum];
    const higherCount = pool.filter((x) => x.semesters[semNum].sgpa > sem.sgpa).length;
    const higherDistinct = new Set(pool.filter((x) => x.semesters[semNum].sgpa > sem.sgpa).map((x) => x.semesters[semNum].sgpa)).size;
    sem.rank = 1 + higherDistinct;
    sem.percentile = Math.round(((poolN - higherCount) / poolN) * 1000) / 10;
  }
  for (const s of students) {
    const sem = s.semesters[semNum];
    if (sem && sem.rank === undefined) { sem.rank = null; sem.percentile = null; }
  }
}

function classAvg(byReg, subjects) {
  const avg = {};
  for (const subj of subjects) {
    let sum = 0, count = 0;
    for (const s of byReg.values()) {
      const p = s.papers[subj.code];
      if (p && !p.absent && p.marks !== null) { sum += p.marks; count++; }
    }
    avg[subj.code] = Math.round((sum / count) * 10) / 10;
  }
  return avg;
}

const PAPERS = { 1: SEM1_SUBJECTS, 2: SEM2_SUBJECTS };
const CLASS_AVG = { 1: classAvg(sem1, SEM1_SUBJECTS), 2: classAvg(sem2, SEM2_SUBJECTS) };

writeFileSync(
  "index-data.json",
  JSON.stringify({ STUDENTS: students, PAPERS, CLASS_AVG }),
  "utf8"
);

console.log(`Students: ${students.length}, cumulative-ranked (cleared both): ${withCgpa.length}`);
