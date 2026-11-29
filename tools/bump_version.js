#!/usr/bin/env node
/* Bumps the addon version in the three places that ship it, and nowhere else.
 *
 *   node tools/bump_version.js patch|minor|major      (default: patch)
 *
 * The release workflow calls this when a commit changes the addon without a
 * version bump, so a forgotten bump can never overwrite an existing release.
 * `--version 3.1.4` sets an exact version instead of incrementing.
 */
const fs = require("fs");
const path = require("path");

const ROOT = path.join(__dirname, "..");
const TOC = path.join(ROOT, "addon", "GoblinPawnStars", "GoblinPawnStars.toc");
const BOOTSTRAP = path.join(ROOT, "addon", "GoblinPawnStars", "Core", "Bootstrap.lua");
const PKG = path.join(ROOT, "package.json");

function readVersion() {
  const toc = fs.readFileSync(TOC, "utf8");
  const match = toc.match(/^## Version:[ \t]*([0-9]+\.[0-9]+\.[0-9]+)[ \t]*\r?$/m);
  if (!match) throw new Error("no version in " + TOC);
  return match[1];
}

function next(current, part) {
  const [major, minor, patch] = current.split(".").map(Number);
  if (part === "major") return `${major + 1}.0.0`;
  if (part === "minor") return `${major}.${minor + 1}.0`;
  return `${major}.${minor}.${patch + 1}`;
}

const args = process.argv.slice(2);
const exactAt = args.indexOf("--version");
let target;
if (exactAt !== -1) {
  target = args[exactAt + 1];
  if (!/^[0-9]+\.[0-9]+\.[0-9]+$/.test(target || "")) {
    throw new Error("--version needs X.Y.Z");
  }
} else {
  const part = args[0] || "patch";
  if (!["patch", "minor", "major"].includes(part)) {
    throw new Error("usage: bump_version.js patch|minor|major [--version X.Y.Z]");
  }
  target = next(readVersion(), part);
}

function replace(file, pattern, build) {
  const text = fs.readFileSync(file, "utf8");
  if (!pattern.test(text)) throw new Error("pattern not found in " + file);
  fs.writeFileSync(file, text.replace(pattern, build(target)));
}

replace(TOC, /^## Version:[ \t]*[0-9]+\.[0-9]+\.[0-9]+[ \t]*$/m, v => `## Version: ${v}`);
replace(BOOTSTRAP, /ns\.VERSION = "[0-9]+\.[0-9]+\.[0-9]+"/, v => `ns.VERSION = "${v}"`);
const pkg = JSON.parse(fs.readFileSync(PKG, "utf8"));
pkg.version = target;
fs.writeFileSync(PKG, JSON.stringify(pkg, null, 2) + "\n");

// The three copies must agree before anything is tagged.
const toc = readVersion();
const bootstrap = fs.readFileSync(BOOTSTRAP, "utf8")
  .match(/ns\.VERSION = "([0-9]+\.[0-9]+\.[0-9]+)"/)[1];
const packaged = JSON.parse(fs.readFileSync(PKG, "utf8")).version;
if (toc !== target || bootstrap !== target || packaged !== target) {
  throw new Error(`version mismatch: toc ${toc}, bootstrap ${bootstrap}, package ${packaged}`);
}
console.log(target);
