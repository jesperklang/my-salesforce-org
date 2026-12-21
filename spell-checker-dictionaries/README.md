## Spell-checker dictionaries

These directories require the extension [Code Spell Checker](https://marketplace.visualstudio.com/items?itemName=streetsidesoftware.code-spell-checker) to be installed in your code editor (e.g., Visual Studio Code) to work.

This directory contains custom dictionary entries used to support spell checking for this workspace, especially project-specific Salesforce terms, acronyms, and other names that are not part of a standard dictionary.

The [`cspell.json`](../cspell.json) file in root configures the spell checker and points it to the dictionaries and settings used by the project.

### Install or update in another project

Download [sync-dictionaries.mjs](./sync-dictionaries.mjs) and run it with Node.js 22 or later from your project's root. No clone or npm install is needed.

```bash
node /path/to/sync-dictionaries.mjs
```

The script creates `spell-checker-dictionaries/` if needed and adds or replaces every `*-dictionary.txt` file from this repository's `main` branch. It leaves other files alone. If you keep your own configuration, make sure it references the dictionaries.

To also **create or overwrite** the project's `cspell.json` with this repository's configuration, run:

```bash
node /path/to/sync-dictionaries.mjs --include-config
```

### AI-suggested words

[ai-use-potential-words](./ai-use-potential-words.txt) is a review queue, not an active dictionary. AI agents append new candidate words from the code they generate or edit, one per line. After review, move accepted words to the appropriate dictionary and remove rejected entries from the queue.

## Related Project Solution

[User Clone](../force-app/user-clone/README.md) is a Lightning Web Component for creating a User from a source User and choosing which user permissions, Permission Sets, Permission Set Groups, Public Groups, Queues, and Permission Set Licenses to assign.
