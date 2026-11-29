#!/usr/bin/env node
/* Prints the patch notes for a version: the matching CHANGELOG.md section, or a
 * commit summary for the range when the changelog has no entry yet.
 *
 *   node tools/release_notes.js <version> [previous-tag]
 *
 * The release workflow pipes this straight into `gh release create --notes-file`.
 */
const fs = require("fs");
const path = require("path");
const { execFileSync } = require("child_process");

const version = process.argv[2];
const previous = process.argv[3];
if (!version) throw new Error("usage: release_notes.js <version> [previous-tag]");

const root = path.join(__dirname, "..");
const changelog = fs.readFileSync(path.join(root, "CHANGELOG.md"), "utf8");
const lines = changelog.split(/\r?\n/);
const start = lines.findIndex(line => line.startsWith(`## [${version}]`));
let body = "";
if (start !== -1) {
  const rest = [];
  for (let i = start + 1; i < lines.length; i += 1) {
    if (/^## \[/.test(lines[i])) break;
    rest.push(lines[i]);
  }
  body = rest.join("\n").trim();
}
if (!body) {
  const range = previous ? `${previous}..HEAD` : "HEAD~10..HEAD";
  body = execFileSync("git", ["log", "--no-merges", "--pretty=- %s", range], {
    cwd: root, encoding: "utf8",
  }).trim() || "- Validation pass, no functional changes.";
  body = "### Changes\n" + body;
}

const toc = fs.readFileSync(
  path.join(root, "addon", "GoblinPawnStars", "GoblinPawnStars.toc"), "utf8");
const tocVersion = (toc.match(/^## Version:[ \t]*(\S+)/m) || [])[1];
if (tocVersion !== version) {
  throw new Error(`notes asked for ${version} but the TOC says ${tocVersion}`);
}

const out = [
  body,
  "",
  "### Install",
  `Extract so that \`GoblinPawnStars/GoblinPawnStars.toc\` sits in \`Interface/AddOns/GoblinPawnStars/\`, ` +
    "then `/reload` and type `/gps`.",
  "",
  "### Verified",
  "`npm run check`, `npm test` (diagnostics, UI smoke and the text benchmark) and the packaged ZIP's " +
    "TOC version are checked by the workflow that publishes this release. No World of Warcraft client " +
    "has rendered this build; TESTING.md is the gate.",
].join("\n");
process.stdout.write(out + "\n");
