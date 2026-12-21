# User Clone

Give your admins a faster, safer way to create users with the right access from day one.

**User Clone** turns a source User into a ready-to-review template. Choose the profile and user details, decide which feature permissions and assignments to carry over, then create the new User in one guided flow.

## What You Can Clone

- **User details:** Profile, Role, Title, Department, Company, Division, locale, language, time zone, and email encoding.
- **User feature permissions:** Selectable User permissions such as Knowledge User and Service Cloud User. Available permissions are discovered from the org, and permissions enabled on the source User are selected by default.
- **Access assignments:** Permission Sets, Permission Set Groups, Public Groups, Queues, and Permission Set Licenses.
- **Password notification:** Optionally ask Salesforce to generate a password and notify the new User immediately.

Assignments from the source User start selected, but each category has its own search, **Match Source User**, and **Clear** controls. Review or change the selections before creating the new User.

## A Smoother Sandbox Workflow

When the component runs in a sandbox, entering an email automatically suggests a Username with `.<sandboxName>` appended. The Username remains editable, and the suffix is not added twice. In production, the email is suggested as the Username without a sandbox suffix.

Salesforce Usernames must be unique across Salesforce orgs. Check that the final Username is available before cloning.

## Add the Component to Salesforce

Deploy the feature folder from your Salesforce DX project:

```bash
sf project deploy start --source-dir force-app/user-clone
```

The folder includes the `userClone` Lightning Web Component and its `UserCloneController` Apex controller.

After deployment, add **Clone User** to a Lightning App, Home page, User Record page, or Lightning Tab. On a User Record page, the current User is selected as the source automatically. On an App, Home, or Tab page, choose a source User in the component.

## Before You Start

- The person using the component needs Salesforce access to the source User and sufficient permissions to create Users and assign the selected access.
- The target Profile, Role, feature permissions, and licenses must be available and valid in the org. Salesforce may reject a User or assignment when org-specific license or configuration requirements are not met.
- A new User is created; passwords, login history, and other source record data are not copied.
- Salesforce enforces Username uniqueness and its normal User creation and assignment rules.

## How It Works

The component loads source User details and available assignment options from `UserCloneController`. Read queries use user-mode access. During creation, the controller validates requested feature permissions against the org's User schema, creates the User, and applies the selected assignments. If User creation or an assignment fails, the transaction is rolled back rather than leaving a partially configured clone.

## Included Files

- `classes/UserCloneController.cls` — loads clone data and creates the User and selected assignments.
- `lwc/userClone/` — Lightning Web Component and its App Builder metadata.
