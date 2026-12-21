import { lstatSync } from "node:fs";
import { mkdir, writeFile } from "node:fs/promises";
import { parseArgs } from "node:util";

const { values } = parseArgs({
  options: { "include-config": { type: "boolean" } },
});

const repo = "jesperklang/my-salesforce-org";
const folder = "spell-checker-dictionaries";

async function download(url) {
  const response = await fetch(url, { signal: AbortSignal.timeout(30000) });
  if (!response.ok) {
    throw new Error(`Could not download ${url}: HTTP ${response.status}`);
  }
  return response;
}

const listing = await download(
  `https://api.github.com/repos/${repo}/contents/${folder}?ref=main`,
);
const files = (await listing.json())
  .filter(
    ({ type, name }) => type === "file" && name.endsWith("-dictionary.txt"),
  )
  .map(({ name }) => `${folder}/${name}`);

if (!files.length)
  throw new Error(`No dictionaries found in ${repo}/${folder}`);
if (values["include-config"]) files.push("cspell.json");

// Finish every download before replacing any local files.
const downloads = await Promise.all(
  files.map(async (file) => {
    const response = await download(
      `https://raw.githubusercontent.com/${repo}/main/${file}`,
    );
    return { file, data: new Uint8Array(await response.arrayBuffer()) };
  }),
);

await mkdir(folder, { recursive: true });
for (const path of [folder, ...files]) {
  if (lstatSync(path, { throwIfNoEntry: false })?.isSymbolicLink()) {
    throw new Error(`Refusing to follow symbolic link: ${path}`);
  }
}
for (const { file, data } of downloads) {
  await writeFile(file, data);
  console.log(`Updated ${file}`);
}
