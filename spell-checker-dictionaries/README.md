## Spell-checker dictionaries

These directories require the extension [Code Spell Checker](https://marketplace.visualstudio.com/items?itemName=streetsidesoftware.code-spell-checker) to be installed in your code editor (e.g., Visual Studio Code) to work.

This directory contains custom dictionary entries used to support spell checking for this workspace, especially project-specific Salesforce terms, acronyms, and other names that are not part of a standard dictionary.

The [`cspell.json`](../cspell.json) file in root configures the spell checker and points it to the dictionaries and settings used by the project.

### AI-suggested words

[ai-use-potential-words](./ai-use-potential-words.txt) is a review queue, not an active dictionary. AI agents append new candidate words from the code they generate or edit, one per line. After review, move accepted words to the appropriate dictionary and remove rejected entries from the queue.
