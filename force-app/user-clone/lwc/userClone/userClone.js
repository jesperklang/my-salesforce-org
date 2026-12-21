import { LightningElement, api, wire } from "lwc";
import { NavigationMixin } from "lightning/navigation";
import { ShowToastEvent } from "lightning/platformShowToastEvent";
import getCloneInitData from "@salesforce/apex/UserCloneController.getCloneInitData";
import cloneUser from "@salesforce/apex/UserCloneController.cloneUser";

const EMPTY_FORM = {
  firstName: "",
  lastName: "",
  email: "",
  username: "",
  alias: "",
  communityNickname: "",
  title: "",
  department: "",
  companyName: "",
  division: "",
  profileId: "",
  userRoleId: "",
  timeZoneSidKey: "",
  localeSidKey: "",
  emailEncodingKey: "",
  languageLocaleKey: "",
  isActive: true,
  sendResetPassword: true
};

const EMPTY_ASSIGNMENTS = {
  userPermissions: [],
  permissionSets: [],
  permissionSetGroups: [],
  publicGroups: [],
  queues: [],
  permissionSetLicenses: []
};

const EMPTY_FILTERS = {
  userPermissions: "",
  permissionSets: "",
  permissionSetGroups: "",
  publicGroups: "",
  queues: "",
  permissionSetLicenses: ""
};

/**
 * Allows administrators to clone a User along with selected Permission Sets,
 * Permission Set Groups, Public Groups, Queues, and Permission Set Licenses.
 */
export default class UserClone extends NavigationMixin(LightningElement) {
  _recordId;
  selectedSourceUserId;

  initData;
  form = { ...EMPTY_FORM };
  selected = { ...EMPTY_ASSIGNMENTS };
  filters = { ...EMPTY_FILTERS };

  usernameTouched = false;
  aliasTouched = false;
  nicknameTouched = false;

  isLoadingInit = false;
  isCloning = false;
  errorMessage = "";
  cloneResult = null;

  userPickerDisplayInfo = {
    primaryField: "Name",
    additionalFields: ["Username"]
  };

  userPickerMatchingInfo = {
    primaryField: { fieldPath: "Name" },
    additionalFields: [{ fieldPath: "Username" }]
  };

  /**
   * Optional User record Id injected when placed on a User Record Page.
   * @returns {string|undefined} Current record Id.
   */
  @api
  get recordId() {
    return this._recordId;
  }

  /**
   * Sets the record Id and pre-selects that User as the source User.
   * @param {string} value User record Id.
   */
  set recordId(value) {
    this._recordId = value;
    if (value && !this.selectedSourceUserId) {
      this.selectedSourceUserId = value;
      this.isLoadingInit = true;
    }
  }

  /**
   * Wires source User details, picklists, and assignment options whenever the selected User changes.
   * @param {object} result Wire adapter response containing data or error.
   */
  @wire(getCloneInitData, { sourceUserId: "$selectedSourceUserId" })
  wiredCloneInitData({ data, error }) {
    if (!this.selectedSourceUserId) {
      this.isLoadingInit = false;
      return;
    }

    if (data) {
      this.initData = data;
      this.errorMessage = "";
      this.populateFormFromSource(data);
      this.isLoadingInit = false;
    } else if (error) {
      this.initData = undefined;
      this.errorMessage = this.extractErrorMessage(error);
      this.isLoadingInit = false;
    }
  }

  /**
   * Indicates whether any loading or cloning operation is in progress.
   * @returns {boolean} True when busy.
   */
  get isBusy() {
    return this.isLoadingInit || this.isCloning;
  }

  /**
   * Accessible spinner text describing the current operation.
   * @returns {string} Spinner alternative text.
   */
  get spinnerText() {
    return this.isCloning ? "Cloning User..." : "Loading User details...";
  }

  /**
   * Indicates whether the source User data has finished loading.
   * @returns {boolean} True when init data is available.
   */
  get hasInitData() {
    return Boolean(this.initData);
  }

  /**
   * Indicates whether the Reset header button should be shown.
   * @returns {boolean} True when a source User is loaded and no success panel is shown.
   */
  get showResetAction() {
    return this.hasInitData && !this.cloneResult;
  }

  /**
   * Returns the loaded source User detail object.
   * @returns {object|undefined} Source User metadata.
   */
  get sourceUser() {
    return this.initData?.sourceUser;
  }

  /**
   * Display label for the source User's active status badge.
   * @returns {string} Active or Inactive.
   */
  get sourceStatusLabel() {
    return this.sourceUser?.isActive ? "Active" : "Inactive";
  }

  /**
   * Display label for the source User's Profile.
   * @returns {string} Profile name or None.
   */
  get sourceProfileDisplay() {
    return this.sourceUser?.profileName || "None";
  }

  /**
   * Display label for the source User's Role.
   * @returns {string} Role name or None.
   */
  get sourceRoleDisplay() {
    return this.sourceUser?.userRoleName || "None";
  }

  /**
   * Combobox options for Profiles.
   * @returns {Array<object>} Profile options.
   */
  get profileOptions() {
    return this.initData?.profiles || [];
  }

  /**
   * Combobox options for Roles including a None option.
   * @returns {Array<object>} Role options.
   */
  get roleOptions() {
    const roles = this.initData?.roles || [];
    return [{ label: "-- None --", value: "" }, ...roles];
  }

  /**
   * Combobox options for Time Zones.
   * @returns {Array<object>} Time Zone options.
   */
  get timeZoneOptions() {
    return this.initData?.timeZones || [];
  }

  /**
   * Combobox options for Locales.
   * @returns {Array<object>} Locale options.
   */
  get localeOptions() {
    return this.initData?.locales || [];
  }

  /**
   * Combobox options for Languages.
   * @returns {Array<object>} Language options.
   */
  get languageOptions() {
    return this.initData?.languages || [];
  }

  /**
   * Combobox options for Email Encodings.
   * @returns {Array<object>} Email Encoding options.
   */
  get emailEncodingOptions() {
    return this.initData?.emailEncodings || [];
  }

  /**
   * Field-level help text for Username, noting automatic sandbox suffix when applicable.
   * @returns {string} Help text string.
   */
  get usernameHelpText() {
    const sandboxName = this.initData?.sandboxName;
    return sandboxName
      ? `Must be unique across all Salesforce orgs. In this sandbox, ".${sandboxName}" is automatically appended when entering Email.`
      : "Must be unique across all Salesforce orgs and formatted like an email address.";
  }

  /**
   * Tab label with live count for User Permissions (feature license checkboxes).
   * @returns {string} Tab label.
   */
  get userPermissionsTabLabel() {
    return `User Permissions (${this.selected.userPermissions.length})`;
  }

  /**
   * Tab label with live count for Permission Sets.
   * @returns {string} Tab label.
   */
  get permissionSetsTabLabel() {
    return `Permission Sets (${this.selected.permissionSets.length})`;
  }

  /**
   * Tab label with live count for Permission Set Groups.
   * @returns {string} Tab label.
   */
  get permissionSetGroupsTabLabel() {
    return `Permission Set Groups (${this.selected.permissionSetGroups.length})`;
  }

  /**
   * Tab label with live count for Public Groups.
   * @returns {string} Tab label.
   */
  get publicGroupsTabLabel() {
    return `Public Groups (${this.selected.publicGroups.length})`;
  }

  /**
   * Tab label with live count for Queues.
   * @returns {string} Tab label.
   */
  get queuesTabLabel() {
    return `Queues (${this.selected.queues.length})`;
  }

  /**
   * Tab label with live count for Permission Set Licenses.
   * @returns {string} Tab label.
   */
  get permissionSetLicensesTabLabel() {
    return `Permission Set Licenses (${this.selected.permissionSetLicenses.length})`;
  }

  /**
   * Filtered User Permission options preserving already-selected items.
   * @returns {Array<object>} Filtered options.
   */
  get filteredUserPermissionOptions() {
    return this.filterOptions(
      this.initData?.availableUserPermissions,
      this.filters.userPermissions,
      this.selected.userPermissions
    );
  }

  /**
   * Filtered Permission Set options preserving already-selected items.
   * @returns {Array<object>} Filtered options.
   */
  get filteredPermissionSetOptions() {
    return this.filterOptions(
      this.initData?.availablePermissionSets,
      this.filters.permissionSets,
      this.selected.permissionSets
    );
  }

  /**
   * Filtered Permission Set Group options preserving already-selected items.
   * @returns {Array<object>} Filtered options.
   */
  get filteredPermissionSetGroupOptions() {
    return this.filterOptions(
      this.initData?.availablePermissionSetGroups,
      this.filters.permissionSetGroups,
      this.selected.permissionSetGroups
    );
  }

  /**
   * Filtered Public Group options preserving already-selected items.
   * @returns {Array<object>} Filtered options.
   */
  get filteredPublicGroupOptions() {
    return this.filterOptions(
      this.initData?.availablePublicGroups,
      this.filters.publicGroups,
      this.selected.publicGroups
    );
  }

  /**
   * Filtered Queue options preserving already-selected items.
   * @returns {Array<object>} Filtered options.
   */
  get filteredQueueOptions() {
    return this.filterOptions(
      this.initData?.availableQueues,
      this.filters.queues,
      this.selected.queues
    );
  }

  /**
   * Filtered Permission Set License options preserving already-selected items.
   * @returns {Array<object>} Filtered options.
   */
  get filteredPermissionSetLicenseOptions() {
    return this.filterOptions(
      this.initData?.availablePermissionSetLicenses,
      this.filters.permissionSetLicenses,
      this.selected.permissionSetLicenses
    );
  }

  /**
   * Summary text of currently selected assignments displayed in the footer.
   * @returns {string} Human-readable summary.
   */
  get selectionSummary() {
    return this.formatCountsSummary({
      userPermissionCount: this.selected.userPermissions.length,
      permissionSetCount: this.selected.permissionSets.length,
      permissionSetGroupCount: this.selected.permissionSetGroups.length,
      publicGroupCount: this.selected.publicGroups.length,
      queueCount: this.selected.queues.length,
      permissionSetLicenseCount: this.selected.permissionSetLicenses.length
    });
  }

  /**
   * Summary text of applied assignments displayed on the success panel.
   * @returns {string} Human-readable summary.
   */
  get cloneResultSummary() {
    return this.cloneResult
      ? `Assigned: ${this.formatCountsSummary(this.cloneResult)}`
      : "";
  }

  /**
   * Handles source User selection changes from the record picker.
   * @param {CustomEvent} event Record picker change event.
   */
  handleSourceUserChange(event) {
    const recordId = event.detail.recordId || undefined;
    this.errorMessage = "";
    this.cloneResult = null;
    this.selectedSourceUserId = recordId;

    if (!recordId) {
      this.initData = undefined;
      this.form = { ...EMPTY_FORM };
      this.selected = { ...EMPTY_ASSIGNMENTS };
      this.filters = { ...EMPTY_FILTERS };
      this.isLoadingInit = false;
      return;
    }

    this.isLoadingInit = true;
  }

  /**
   * Handles text and combobox field changes on the new User form,
   * auto-suggesting Alias, Nickname, and Username until manually edited.
   * @param {CustomEvent} event Input change event.
   */
  handleFieldChange(event) {
    const fieldName = event.target.name;
    const value = event.detail.value ?? "";

    if (fieldName === "username") {
      this.usernameTouched = true;
    } else if (fieldName === "alias") {
      this.aliasTouched = true;
    } else if (fieldName === "communityNickname") {
      this.nicknameTouched = true;
    }

    const updatedForm = { ...this.form, [fieldName]: value };

    if (fieldName === "firstName" || fieldName === "lastName") {
      if (!this.aliasTouched) {
        updatedForm.alias = this.suggestAlias(
          updatedForm.firstName,
          updatedForm.lastName
        );
      }
      if (!this.nicknameTouched && !updatedForm.email) {
        updatedForm.communityNickname = this.suggestNickname(
          updatedForm.firstName,
          updatedForm.lastName,
          ""
        );
      }
    }

    if (fieldName === "email") {
      if (!this.usernameTouched) {
        updatedForm.username = this.suggestUsername(value);
      }
      if (!this.nicknameTouched) {
        updatedForm.communityNickname = this.suggestNickname(
          updatedForm.firstName,
          updatedForm.lastName,
          value
        );
      }
    }

    this.form = updatedForm;
  }

  /**
   * Handles checkbox field changes on the new User form.
   * @param {CustomEvent} event Checkbox change event.
   */
  handleCheckboxChange(event) {
    const fieldName = event.target.name;
    this.form = { ...this.form, [fieldName]: event.detail.checked };
  }

  /**
   * Updates the search filter for a specific assignment category.
   * @param {CustomEvent} event Search input change event.
   */
  handleFilterChange(event) {
    const category = event.target.dataset.category;
    this.filters = { ...this.filters, [category]: event.detail.value || "" };
  }

  /**
   * Updates selected assignment Ids for a specific category from a dual-listbox.
   * @param {CustomEvent} event Dual-listbox change event.
   */
  handleAssignmentChange(event) {
    const category = event.target.dataset.category;
    this.selected = { ...this.selected, [category]: [...event.detail.value] };
  }

  /**
   * Restores a single assignment category to match the source User's assignments.
   * @param {CustomEvent} event Button click event.
   */
  handleMatchSource(event) {
    const category = event.target.dataset.category;
    const sourceMap = this.getSourceAssignmentMap();
    this.selected = {
      ...this.selected,
      [category]: [...(sourceMap[category] || [])]
    };
  }

  /**
   * Clears all selections for a single assignment category.
   * @param {CustomEvent} event Button click event.
   */
  handleClearCategory(event) {
    const category = event.target.dataset.category;
    this.selected = { ...this.selected, [category]: [] };
  }

  /**
   * Resets all form fields and assignment selections back to the loaded source User.
   */
  handleReset() {
    this.errorMessage = "";
    if (this.initData) {
      this.populateFormFromSource(this.initData);
    }
  }

  /**
   * Validates the form and invokes Apex to clone the User and selected assignments.
   */
  async handleClone() {
    this.errorMessage = "";
    if (!this.validateForm()) {
      return;
    }

    this.isCloning = true;
    try {
      const request = {
        firstName: this.form.firstName,
        lastName: this.form.lastName,
        email: this.form.email,
        username: this.form.username,
        alias: this.form.alias,
        communityNickname: this.form.communityNickname,
        title: this.form.title,
        department: this.form.department,
        companyName: this.form.companyName,
        division: this.form.division,
        profileId: this.form.profileId,
        userRoleId: this.form.userRoleId || null,
        timeZoneSidKey: this.form.timeZoneSidKey,
        localeSidKey: this.form.localeSidKey,
        emailEncodingKey: this.form.emailEncodingKey,
        languageLocaleKey: this.form.languageLocaleKey,
        isActive: this.form.isActive,
        sendResetPassword: this.form.sendResetPassword,
        userPermissionFields: this.selected.userPermissions,
        permissionSetIds: this.selected.permissionSets,
        permissionSetGroupIds: this.selected.permissionSetGroups,
        publicGroupIds: this.selected.publicGroups,
        queueIds: this.selected.queues,
        permissionSetLicenseIds: this.selected.permissionSetLicenses
      };

      const result = await cloneUser({ request });
      this.cloneResult = result;
      this.dispatchEvent(
        new ShowToastEvent({
          title: "User Cloned",
          message: `${result.fullName} (${result.username}) was created successfully.`,
          variant: "success"
        })
      );
    } catch (error) {
      this.errorMessage = this.extractErrorMessage(error);
      this.dispatchEvent(
        new ShowToastEvent({
          title: "Error Cloning User",
          message: this.errorMessage,
          variant: "error"
        })
      );
    } finally {
      this.isCloning = false;
    }
  }

  /**
   * Navigates to the newly created User record page via NavigationMixin.
   */
  handleNavigateToNewUser() {
    if (!this.cloneResult?.userId) {
      return;
    }
    this[NavigationMixin.Navigate]({
      type: "standard__recordPage",
      attributes: {
        recordId: this.cloneResult.userId,
        objectApiName: "User",
        actionName: "view"
      }
    });
  }

  /**
   * Returns from the success state to the clone form for cloning another User.
   */
  handleCloneAnother() {
    this.cloneResult = null;
    this.errorMessage = "";
    if (this.initData) {
      this.populateFormFromSource(this.initData);
    }
  }

  /**
   * Populates form defaults and pre-selected assignments from the loaded source User data.
   * @param {object} data CloneInitData payload from Apex.
   */
  populateFormFromSource(data) {
    const src = data.sourceUser;
    this.usernameTouched = false;
    this.aliasTouched = false;
    this.nicknameTouched = false;

    this.form = {
      ...EMPTY_FORM,
      title: src.title || "",
      department: src.department || "",
      companyName: src.companyName || "",
      division: src.division || "",
      profileId: src.profileId || "",
      userRoleId: src.userRoleId || "",
      timeZoneSidKey: src.timeZoneSidKey || "",
      localeSidKey: src.localeSidKey || "",
      emailEncodingKey: src.emailEncodingKey || "",
      languageLocaleKey: src.languageLocaleKey || "",
      isActive: true,
      sendResetPassword: true
    };

    const sourceMap = this.getSourceAssignmentMap(data);
    this.selected = {
      userPermissions: [...sourceMap.userPermissions],
      permissionSets: [...sourceMap.permissionSets],
      permissionSetGroups: [...sourceMap.permissionSetGroups],
      publicGroups: [...sourceMap.publicGroups],
      queues: [...sourceMap.queues],
      permissionSetLicenses: [...sourceMap.permissionSetLicenses]
    };
    this.filters = { ...EMPTY_FILTERS };
  }

  /**
   * Maps assignment category keys to the source User's assignment arrays.
   * @param {object} [data=this.initData] Optional CloneInitData payload.
   * @returns {object} Map of category name to array of Ids or field API names.
   */
  getSourceAssignmentMap(data = this.initData) {
    return {
      userPermissions: data?.sourceUserPermissionFields || [],
      permissionSets: data?.sourcePermissionSetIds || [],
      permissionSetGroups: data?.sourcePermissionSetGroupIds || [],
      publicGroups: data?.sourcePublicGroupIds || [],
      queues: data?.sourceQueueIds || [],
      permissionSetLicenses: data?.sourcePermissionSetLicenseIds || []
    };
  }

  /**
   * Filters dual-listbox options by search term while retaining all selected values.
   * @param {Array<object>} options Full option list.
   * @param {string} searchTerm User-entered search text.
   * @param {Array<string>} selectedValues Currently selected option values.
   * @returns {Array<object>} Filtered options safe for lightning-dual-listbox.
   */
  filterOptions(options, searchTerm, selectedValues) {
    const list = options || [];
    const term = (searchTerm || "").trim().toLowerCase();
    if (!term) {
      return list;
    }
    const selectedSet = new Set(selectedValues || []);
    return list.filter(
      (opt) =>
        selectedSet.has(opt.value) ||
        (opt.label && opt.label.toLowerCase().includes(term))
    );
  }

  /**
   * Validates all inputs and comboboxes on the form.
   * @returns {boolean} True when every field is valid.
   */
  validateForm() {
    const fields = this.template.querySelectorAll(
      "lightning-input, lightning-combobox"
    );
    let allValid = true;
    fields.forEach((field) => {
      if (!field.reportValidity()) {
        allValid = false;
      }
    });
    return allValid;
  }

  /**
   * Generates a default Username from email, appending .<sandboxName> when running in a Sandbox.
   * @param {string} email User's email address.
   * @returns {string} Suggested username.
   */
  suggestUsername(email) {
    const trimmed = (email || "").trim();
    if (!trimmed) {
      return "";
    }
    const sandboxName = this.initData?.sandboxName;
    if (!sandboxName) {
      return trimmed;
    }
    const suffix = `.${sandboxName}`;
    return trimmed.toLowerCase().endsWith(suffix.toLowerCase())
      ? trimmed
      : `${trimmed}${suffix}`;
  }

  /**
   * Generates a default 8-character User Alias from first and last name.
   * @param {string} firstName User's first name.
   * @param {string} lastName User's last name.
   * @returns {string} Suggested alias.
   */
  suggestAlias(firstName, lastName) {
    const cleanFirst = (firstName || "").replace(/[^a-zA-Z0-9]/g, "");
    const cleanLast = (lastName || "").replace(/[^a-zA-Z0-9]/g, "");
    return (cleanFirst.slice(0, 1) + cleanLast.slice(0, 7)).toLowerCase();
  }

  /**
   * Generates a default Community Nickname from email or name.
   * @param {string} firstName User's first name.
   * @param {string} lastName User's last name.
   * @param {string} email User's email address.
   * @returns {string} Suggested nickname (max 40 characters).
   */
  suggestNickname(firstName, lastName, email) {
    if (email && email.includes("@")) {
      return email.split("@")[0].slice(0, 40);
    }
    const parts = [firstName, lastName]
      .map((part) => (part || "").trim().replace(/\s+/g, "."))
      .filter(Boolean);
    return parts.join(".").toLowerCase().slice(0, 40);
  }

  /**
   * Formats assignment counts into a readable summary string.
   * @param {object} counts Object containing counts per assignment type.
   * @returns {string} Formatted summary string.
   */
  formatCountsSummary(counts) {
    const userPermCount = counts.userPermissionCount ?? 0;
    const parts = [
      `${userPermCount} User Permission${userPermCount === 1 ? "" : "s"}`,
      `${counts.permissionSetCount} Permission Set${counts.permissionSetCount === 1 ? "" : "s"}`,
      `${counts.permissionSetGroupCount} Permission Set Group${counts.permissionSetGroupCount === 1 ? "" : "s"}`,
      `${counts.publicGroupCount} Public Group${counts.publicGroupCount === 1 ? "" : "s"}`,
      `${counts.queueCount} Queue${counts.queueCount === 1 ? "" : "s"}`,
      `${counts.permissionSetLicenseCount} Permission Set License${counts.permissionSetLicenseCount === 1 ? "" : "s"}`
    ];
    return parts.join(" · ");
  }

  /**
   * Extracts a readable message from an LDS or Apex error object.
   * @param {object} error Error returned by wire or imperative Apex.
   * @returns {string} Human-readable error message.
   */
  extractErrorMessage(error) {
    if (!error) {
      return "An unexpected error occurred.";
    }
    if (typeof error === "string") {
      return error;
    }
    if (error.body?.message) {
      return error.body.message;
    }
    if (Array.isArray(error.body) && error.body.length > 0) {
      return error.body.map((item) => item.message).join(" ");
    }
    return error.message || "An unexpected error occurred.";
  }
}
