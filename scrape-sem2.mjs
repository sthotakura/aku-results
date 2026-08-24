import { chromium } from "playwright";
import { readFileSync, existsSync, mkdirSync, writeFileSync } from "node:fs";

const URL = "https://pg.akuexams.com/Student_Results.aspx";
const OUT_DIR = "./results/sem2";
const HEADED = process.argv.includes("--headed");
const LIMIT = (() => {
  const i = process.argv.indexOf("--limit");
  return i !== -1 ? parseInt(process.argv[i + 1], 10) : null;
})();
const DELAY_MS = 1500;
const MAX_ATTEMPTS = 3;

function getRegNos() {
  const csv = readFileSync("./results-sem1.csv", "utf8");
  const lines = csv.split(/\r?\n/).slice(1);
  return lines
    .map((line) => line.split(",")[0].trim())
    .filter((regNo) => /^\d+$/.test(regNo));
}

function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

async function fetchOne(page, regNo) {
  await page.goto(URL, { waitUntil: "networkidle" });

  // Entering the reg no triggers its own postback (onchange -> __doPostBack)
  // which is what actually populates the semester dropdown's options.
  await page.fill("#ContentPlaceHolder1_txtregno", regNo);
  await Promise.all([
    page.waitForResponse((res) => res.url().includes("Student_Results.aspx")),
    page.locator("#ContentPlaceHolder1_txtregno").press("Tab"),
  ]);

  // Selecting the semester fires its own postback too (ddlSem onchange).
  await Promise.all([
    page.waitForResponse((res) => res.url().includes("Student_Results.aspx")),
    page.selectOption("#ContentPlaceHolder1_ddlSem", "2", { timeout: 10000 }),
  ]);

  await Promise.all([
    page.waitForResponse((res) => res.url().includes("Student_Results.aspx")),
    page.click("#ContentPlaceHolder1_btnGetResult"),
  ]);

  await page.waitForTimeout(500);
  return page.content();
}

async function main() {
  mkdirSync(OUT_DIR, { recursive: true });

  let regNos = getRegNos().filter(
    (regNo) => !existsSync(`${OUT_DIR}/${regNo}.html`)
  );
  if (LIMIT) regNos = regNos.slice(0, LIMIT);

  console.log(`${regNos.length} reg nos to fetch (skipping already-saved ones)`);

  const browser = await chromium.launch({ headless: !HEADED });
  const page = await browser.newPage();
  const failures = [];

  for (const [i, regNo] of regNos.entries()) {
    let html = null;
    for (let attempt = 1; attempt <= MAX_ATTEMPTS && !html; attempt++) {
      try {
        html = await fetchOne(page, regNo);
      } catch (err) {
        console.log(`  [${regNo}] attempt ${attempt} failed: ${err.message}`);
        await sleep(1000);
      }
    }

    if (html) {
      writeFileSync(`${OUT_DIR}/${regNo}.html`, html, "utf8");
      console.log(`[${i + 1}/${regNos.length}] ${regNo} saved`);
    } else {
      failures.push(regNo);
      console.log(`[${i + 1}/${regNos.length}] ${regNo} FAILED after ${MAX_ATTEMPTS} attempts`);
    }

    await sleep(DELAY_MS);
  }

  await browser.close();

  console.log(`\nDone. ${regNos.length - failures.length} saved, ${failures.length} failed.`);
  if (failures.length) {
    console.log("Failed reg nos:", failures.join(", "));
  }
}

main();
