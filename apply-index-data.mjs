import { readFileSync, writeFileSync } from "node:fs";

const data = JSON.parse(readFileSync("index-data.json", "utf8"));
const html = readFileSync("index.html", "utf8");

const patterns = [
  [/const STUDENTS=.*?;\r?\n/, `const STUDENTS=${JSON.stringify(data.STUDENTS)};\r\n`],
  [/const CLASS_AVG=.*?;\r?\n/, `const CLASS_AVG=${JSON.stringify(data.CLASS_AVG)};\r\n`],
  [/const PAPERS=.*?;\r?\n/, `const PAPERS=${JSON.stringify(data.PAPERS)};\r\n`],
];

let replaced = html;
for (const [pattern, replacement] of patterns) {
  if (!pattern.test(replaced)) {
    console.error(`No match for ${pattern} — check that index.html still has this const line.`);
    process.exit(1);
  }
  replaced = replaced.replace(pattern, replacement);
}

writeFileSync("index.html", replaced, "utf8");
console.log("index.html updated with fresh STUDENTS/CLASS_AVG/PAPERS data.");
