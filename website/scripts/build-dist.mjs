import fs from "node:fs";
import path from "node:path";

const root = process.cwd();
const outDir = path.join(root, "dist");

const STATIC_FILES = [
  "index.html",
  "releases.html",
  "privacy.html",
  "terms.html",
  "favicon.png",
  "google33712e7cae27be1e.html",
  "robots.txt",
  "sitemap.xml"
];

fs.rmSync(outDir, { recursive: true, force: true });
fs.mkdirSync(outDir, { recursive: true });

for (const file of STATIC_FILES) {
  const src = path.join(root, file);
  if (fs.existsSync(src)) {
    fs.copyFileSync(src, path.join(outDir, file));
  }
}

const assetsSrc = path.join(root, "assets");
if (fs.existsSync(assetsSrc)) {
  fs.cpSync(assetsSrc, path.join(outDir, "assets"), { recursive: true });
}

console.log(`Built static publish directory: ${outDir}`);
