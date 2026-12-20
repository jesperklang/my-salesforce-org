---
name: sfdc-validate
description: Check Salesforce source (Apex classes and triggers, LWC and Aura JavaScript, custom objects and fields, permission sets, Flows) with SF Validate and fix every error and warning it reports. Use before and after creating or changing Salesforce source files in this project.
---

# SF Validate

This Salesforce project uses SF Validate to check Salesforce source files (including Apex classes and triggers, LWC and Aura JavaScript, custom objects and fields, permission sets, Flows, and any custom rules configured in `.vscode/settings.json`) in the package directories of `sfdx-project.json`.

**Before you create or change files, retrieve the active rules so your code follows them from the start:**

- For the specific files you are about to create or change:

  ```sh
  node .sf-validate/sf-validate.cjs --list-rules <files or folders>
  ```

- Or to load all active rules configured for the project:

  ```sh
  node .sf-validate/sf-validate.cjs --list-rules
  ```

Add `--format json` for machine-readable output.

**After you create or change any of these files, check them with SF Validate before you finish:**

1. From the project root, run:

   ```sh
   node .sf-validate/sf-validate.cjs <changed files or folders>
   ```

   Without paths, it checks every package directory. Add `--format json` for machine-readable output. In VS Code you can instead read the problems for the changed files; SF Validate problems have the source `SF Validate`.
2. Fix every error and warning in the files you created or changed. Each problem names its rule in brackets, such as `[apex-dml-access-mode]`, and its message ends with `Fix:` followed by the change to make.
3. Run the command again until those files have no problems. Exit code 0 means no errors remain, 1 means errors remain, and 2 means the command could not run.

**Rules:**

- Never hide a problem instead of fixing it: do not turn rules off, change `sfValidate.*` settings, move code into comments or strings, or add `VALID` or `NO-VALIDATION` comments.
- If a problem must stay because the user explicitly asked for that behavior, such as an administrator permission set with Modify All Data, keep it and tell the user which rule still reports it and why. Add a `VALID` comment with the reason on that line, such as `// VALID: admins need full access` or `<!-- VALID: admins need full access -->`, only if the user asks you to.
- Report problems in files you did not change, but fix them only when the user asks.
- Choose access modes deliberately: use `WITH USER_MODE` and `as user` by default, and `WITH SYSTEM_MODE` or `as system` only when the code must bypass the running user's permissions.
