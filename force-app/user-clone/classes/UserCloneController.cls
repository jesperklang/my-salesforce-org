/**
 * Controller for the userClone Lightning Web Component.
 * Loads a source User's details and security/group assignments and creates a cloned User
 * with the administrator-selected Permission Sets, Permission Set Groups, Public Groups,
 * Queues, and Permission Set Licenses.
 */
public with sharing class UserCloneController {
  private static final Integer MAX_OPTION_ROWS = 1000;
  private static final String USER_PERMISSION_FIELD_PREFIX = 'UserPermissions';

  /**
   * Loads source User details, form picklist options, available org assignments,
   * and the source User's current assignments.
   * @param sourceUserId Id of the User to clone.
   * @return Populated CloneInitData wrapper for the LWC.
   * @throws AuraHandledException When sourceUserId is null, User is not found, or a query fails.
   */
  @AuraEnabled(cacheable=true)
  public static CloneInitData getCloneInitData(Id sourceUserId) {
    if (sourceUserId == null) {
      throw buildAuraException('A source User must be selected.');
    }

    try {
      User sourceUser = querySourceUser(sourceUserId);
      CloneInitData data = new CloneInitData();
      data.sandboxName = getSandboxName();
      data.sourceUser = new SourceUserDetail(sourceUser);
      data.profiles = queryProfileOptions();
      data.roles = queryRoleOptions();
      data.timeZones = getPicklistOptions(User.TimeZoneSidKey);
      data.locales = getPicklistOptions(User.LocaleSidKey);
      data.languages = getPicklistOptions(User.LanguageLocaleKey);
      data.emailEncodings = getPicklistOptions(User.EmailEncodingKey);

      Map<String, Schema.DescribeFieldResult> userPermFields = describeUserPermissionFields();
      data.availableUserPermissions = buildUserPermissionOptions(
        userPermFields
      );
      data.availablePermissionSets = queryAvailablePermissionSets();
      data.availablePermissionSetGroups = queryAvailablePermissionSetGroups();
      data.availablePublicGroups = queryAvailableGroups('Regular');
      data.availableQueues = queryAvailableGroups('Queue');
      data.availablePermissionSetLicenses = queryAvailablePermissionSetLicenses();

      data.sourceUserPermissionFields = querySourceUserPermissions(
        sourceUserId,
        userPermFields.keySet()
      );
      populateSourcePermissionAssignments(sourceUserId, data);
      populateSourceGroupAssignments(sourceUserId, data);
      data.sourcePermissionSetLicenseIds = querySourcePermissionSetLicenseIds(
        sourceUserId
      );

      return data;
    } catch (AuraHandledException ex) {
      throw ex;
    } catch (Exception ex) {
      throw buildAuraException(
        'Failed to load User clone data: ' + ex.getMessage()
      );
    }
  }

  /**
   * Creates a new User based on the submitted clone request and assigns the selected
   * Permission Set Licenses, Permission Sets, Permission Set Groups, Public Groups, and Queues.
   * Rolls back the entire transaction if any step fails.
   * @param request Populated CloneUserRequest containing new User fields and selected assignment Ids.
   * @return CloneResult with the created User's Id and assignment counts.
   * @throws AuraHandledException When validation fails or DML encounters an error.
   */
  @AuraEnabled
  public static CloneResult cloneUser(CloneUserRequest request) {
    validateCloneRequest(request);

    Savepoint sp = Database.setSavepoint();
    try {
      Set<String> validUserPermissions = extractValidUserPermissions(
        request.userPermissionFields
      );
      User newUser = buildUserRecord(request, validUserPermissions);
      Database.DMLOptions dmlOptions = new Database.DMLOptions();
      dmlOptions.EmailHeader.triggerUserEmail = request.sendResetPassword == true;

      Database.SaveResult userResult = Database.insert(
        newUser,
        dmlOptions,
        AccessLevel.USER_MODE
      );
      if (!userResult.isSuccess()) {
        Database.rollback(sp);
        throw buildAuraException(extractSaveErrors(userResult));
      }

      Id newUserId = userResult.getId();
      Integer pslCount = insertPermissionSetLicenses(
        newUserId,
        request.permissionSetLicenseIds
      );
      AssignmentCounts permCounts = insertPermissionAssignments(
        newUserId,
        request.permissionSetIds,
        request.permissionSetGroupIds
      );
      GroupCounts groupCounts = insertGroupMembers(
        newUserId,
        request.publicGroupIds,
        request.queueIds
      );

      CloneResult result = new CloneResult();
      result.userId = newUserId;
      result.username = newUser.Username;
      result.fullName = formatFullName(newUser.FirstName, newUser.LastName);
      result.userPermissionCount = validUserPermissions.size();
      result.permissionSetCount = permCounts.permissionSetCount;
      result.permissionSetGroupCount = permCounts.permissionSetGroupCount;
      result.publicGroupCount = groupCounts.publicGroupCount;
      result.queueCount = groupCounts.queueCount;
      result.permissionSetLicenseCount = pslCount;
      return result;
    } catch (AuraHandledException ex) {
      Database.rollback(sp);
      throw ex;
    } catch (DmlException ex) {
      Database.rollback(sp);
      throw buildAuraException(ex.getDmlMessage(0));
    } catch (Exception ex) {
      Database.rollback(sp);
      throw buildAuraException('Failed to clone User: ' + ex.getMessage());
    }
  }

  /**
   * Queries the source User record by Id.
   * @param sourceUserId Id of the User to retrieve.
   * @return The matching User record.
   * @throws AuraHandledException When no matching User is found.
   */
  private static User querySourceUser(Id sourceUserId) {
    List<User> users = [
      SELECT
        Id,
        Name,
        FirstName,
        LastName,
        Email,
        Username,
        Alias,
        CommunityNickname,
        Title,
        Department,
        CompanyName,
        Division,
        ProfileId,
        Profile.Name,
        UserRoleId,
        UserRole.Name,
        TimeZoneSidKey,
        LocaleSidKey,
        EmailEncodingKey,
        LanguageLocaleKey,
        IsActive
      FROM User
      WHERE Id = :sourceUserId
      WITH USER_MODE
      LIMIT 1
    ];
    if (users.isEmpty()) {
      throw buildAuraException('The selected source User could not be found.');
    }
    return users[0];
  }

  /**
   * Queries all accessible Profiles as combobox options.
   * @return Ordered list of Profile OptionItems.
   */
  private static List<OptionItem> queryProfileOptions() {
    List<OptionItem> options = new List<OptionItem>();
    for (Profile prof : [
      SELECT Id, Name
      FROM Profile
      WITH USER_MODE
      ORDER BY Name ASC
      LIMIT :MAX_OPTION_ROWS
    ]) {
      options.add(new OptionItem(prof.Name, prof.Id));
    }
    return options;
  }

  /**
   * Queries all accessible UserRoles as combobox options.
   * @return Ordered list of UserRole OptionItems.
   */
  private static List<OptionItem> queryRoleOptions() {
    List<OptionItem> options = new List<OptionItem>();
    for (UserRole role : [
      SELECT Id, Name
      FROM UserRole
      WITH USER_MODE
      ORDER BY Name ASC
      LIMIT :MAX_OPTION_ROWS
    ]) {
      options.add(new OptionItem(role.Name, role.Id));
    }
    return options;
  }

  /**
   * Converts active picklist entries of a User field into OptionItems.
   * @param fieldToken Schema.SObjectField token to describe.
   * @return List of active picklist OptionItems.
   */
  private static List<OptionItem> getPicklistOptions(
    Schema.SObjectField fieldToken
  ) {
    List<OptionItem> options = new List<OptionItem>();
    for (
      Schema.PicklistEntry entry : fieldToken.getDescribe().getPicklistValues()
    ) {
      if (entry.isActive()) {
        options.add(new OptionItem(entry.getLabel(), entry.getValue()));
      }
    }
    return options;
  }

  /**
   * Queries assignable standalone Permission Sets (excluding profile-owned and group-owned sets).
   * @return Ordered list of Permission Set OptionItems.
   */
  private static List<OptionItem> queryAvailablePermissionSets() {
    List<OptionItem> options = new List<OptionItem>();
    for (PermissionSet permSet : [
      SELECT Id, Label, Name
      FROM PermissionSet
      WHERE IsOwnedByProfile = FALSE AND PermissionSetGroupId = NULL
      WITH USER_MODE
      ORDER BY Label ASC
      LIMIT :MAX_OPTION_ROWS
    ]) {
      options.add(new OptionItem(permSet.Label, permSet.Id));
    }
    return options;
  }

  /**
   * Queries available Permission Set Groups in the org.
   * @return Ordered list of Permission Set Group OptionItems.
   */
  private static List<OptionItem> queryAvailablePermissionSetGroups() {
    List<OptionItem> options = new List<OptionItem>();
    for (PermissionSetGroup permSetGroup : [
      SELECT Id, MasterLabel, DeveloperName
      FROM PermissionSetGroup
      WITH USER_MODE
      ORDER BY MasterLabel ASC
      LIMIT :MAX_OPTION_ROWS
    ]) {
      options.add(new OptionItem(permSetGroup.MasterLabel, permSetGroup.Id));
    }
    return options;
  }

  /**
   * Queries available Groups of a specific Type (e.g., Regular or Queue).
   * @param groupType The Group.Type value to filter by.
   * @return Ordered list of Group OptionItems.
   */
  private static List<OptionItem> queryAvailableGroups(String groupType) {
    List<OptionItem> options = new List<OptionItem>();
    for (Group grp : [
      SELECT Id, Name, DeveloperName
      FROM Group
      WHERE Type = :groupType
      WITH USER_MODE
      ORDER BY Name ASC
      LIMIT :MAX_OPTION_ROWS
    ]) {
      String label = String.isNotBlank(grp.Name) ? grp.Name : grp.DeveloperName;
      options.add(new OptionItem(label, grp.Id));
    }
    return options;
  }

  /**
   * Queries available Permission Set Licenses with usage counts in their labels.
   * @return Ordered list of Permission Set License OptionItems.
   */
  private static List<OptionItem> queryAvailablePermissionSetLicenses() {
    List<OptionItem> options = new List<OptionItem>();
    for (PermissionSetLicense psl : [
      SELECT Id, MasterLabel, TotalLicenses, UsedLicenses
      FROM PermissionSetLicense
      WITH USER_MODE
      ORDER BY MasterLabel ASC
      LIMIT :MAX_OPTION_ROWS
    ]) {
      String usage = psl.TotalLicenses != null && psl.UsedLicenses != null
        ? ' (' + psl.UsedLicenses + '/' + psl.TotalLicenses + ' used)'
        : '';
      options.add(new OptionItem(psl.MasterLabel + usage, psl.Id));
    }
    return options;
  }

  /**
   * Populates the source User's direct Permission Set Ids and Permission Set Group Ids.
   * @param sourceUserId Id of the source User.
   * @param data Target CloneInitData wrapper to populate.
   */
  private static void populateSourcePermissionAssignments(
    Id sourceUserId,
    CloneInitData data
  ) {
    Set<Id> permSetIds = new Set<Id>();
    Set<Id> permSetGroupIds = new Set<Id>();

    for (PermissionSetAssignment psa : [
      SELECT PermissionSetId, PermissionSetGroupId
      FROM PermissionSetAssignment
      WHERE
        AssigneeId = :sourceUserId
        AND PermissionSet.IsOwnedByProfile = FALSE
      WITH USER_MODE
    ]) {
      if (psa.PermissionSetGroupId != null) {
        permSetGroupIds.add(psa.PermissionSetGroupId);
      } else if (psa.PermissionSetId != null) {
        permSetIds.add(psa.PermissionSetId);
      }
    }

    data.sourcePermissionSetIds = new List<Id>(permSetIds);
    data.sourcePermissionSetGroupIds = new List<Id>(permSetGroupIds);
  }

  /**
   * Populates the source User's Public Group Ids and Queue Ids.
   * @param sourceUserId Id of the source User.
   * @param data Target CloneInitData wrapper to populate.
   */
  private static void populateSourceGroupAssignments(
    Id sourceUserId,
    CloneInitData data
  ) {
    Set<Id> publicGroupIds = new Set<Id>();
    Set<Id> queueIds = new Set<Id>();

    for (GroupMember member : [
      SELECT GroupId, Group.Type
      FROM GroupMember
      WHERE
        UserOrGroupId = :sourceUserId
        AND Group.Type IN ('Regular', 'Queue')
      WITH USER_MODE
    ]) {
      if (member.Group.Type == 'Regular') {
        publicGroupIds.add(member.GroupId);
      } else if (member.Group.Type == 'Queue') {
        queueIds.add(member.GroupId);
      }
    }

    data.sourcePublicGroupIds = new List<Id>(publicGroupIds);
    data.sourceQueueIds = new List<Id>(queueIds);
  }

  /**
   * Queries the source User's assigned Permission Set License Ids.
   * @param sourceUserId Id of the source User.
   * @return List of PermissionSetLicense Ids assigned to the source User.
   */
  private static List<Id> querySourcePermissionSetLicenseIds(Id sourceUserId) {
    Set<Id> licenseIds = new Set<Id>();
    for (PermissionSetLicenseAssign assign : [
      SELECT PermissionSetLicenseId
      FROM PermissionSetLicenseAssign
      WHERE AssigneeId = :sourceUserId
      WITH USER_MODE
    ]) {
      licenseIds.add(assign.PermissionSetLicenseId);
    }
    return new List<Id>(licenseIds);
  }

  /**
   * Validates required fields on the incoming CloneUserRequest.
   * @param request Request payload from the LWC.
   * @throws AuraHandledException When any required field is missing.
   */
  private static void validateCloneRequest(CloneUserRequest request) {
    if (request == null) {
      throw buildAuraException('Clone request payload is required.');
    }
    if (String.isBlank(request.lastName)) {
      throw buildAuraException('Last Name is required.');
    }
    if (String.isBlank(request.email)) {
      throw buildAuraException('Email is required.');
    }
    if (String.isBlank(request.username)) {
      throw buildAuraException('Username is required.');
    }
    if (String.isBlank(request.alias)) {
      throw buildAuraException('Alias is required.');
    }
    if (String.isBlank(request.communityNickname)) {
      throw buildAuraException('Nickname is required.');
    }
    if (request.profileId == null) {
      throw buildAuraException('Profile is required.');
    }
    if (
      String.isBlank(request.timeZoneSidKey) ||
      String.isBlank(request.localeSidKey) ||
      String.isBlank(request.emailEncodingKey) ||
      String.isBlank(request.languageLocaleKey)
    ) {
      throw buildAuraException(
        'Time Zone, Locale, Language, and Email Encoding are required.'
      );
    }
  }

  /**
   * Returns the sandbox name for the current org, or null when running outside a sandbox.
   * @return Lowercase sandbox name or null.
   */
  private static String getSandboxName() {
    System.Domain domainInfo = System.DomainParser.parse(URL.getOrgDomainUrl());
    return domainInfo?.getSandboxName();
  }

  /**
   * Describes all accessible and createable boolean UserPermissions* fields on User.
   * @return Map of field API name to DescribeFieldResult.
   */
  private static Map<String, Schema.DescribeFieldResult> describeUserPermissionFields() {
    Map<String, Schema.DescribeFieldResult> results = new Map<String, Schema.DescribeFieldResult>();
    for (
      Schema.SObjectField fieldToken : Schema.SObjectType.User.fields.getMap()
        .values()
    ) {
      Schema.DescribeFieldResult dfr = fieldToken.getDescribe();
      String fieldName = dfr.getName();
      if (
        fieldName.startsWithIgnoreCase(USER_PERMISSION_FIELD_PREFIX) &&
        dfr.getType() == Schema.DisplayType.BOOLEAN &&
        dfr.isAccessible() &&
        dfr.isCreateable()
      ) {
        results.put(fieldName, dfr);
      }
    }
    return results;
  }

  /**
   * Builds alphabetically sorted OptionItems for User feature permission checkboxes.
   * @param userPermFields Described UserPermissions* fields.
   * @return Sorted list of OptionItems (label = field label, value = field API name).
   */
  private static List<OptionItem> buildUserPermissionOptions(
    Map<String, Schema.DescribeFieldResult> userPermFields
  ) {
    List<OptionItem> options = new List<OptionItem>();
    for (String fieldName : userPermFields.keySet()) {
      options.add(
        new OptionItem(userPermFields.get(fieldName).getLabel(), fieldName)
      );
    }
    options.sort();
    return options;
  }

  /**
   * Queries which UserPermissions* boolean fields are enabled on the source User.
   * @param sourceUserId Id of the source User.
   * @param fieldNames Allowlisted UserPermissions* field API names from Schema describe.
   * @return List of field API names that are true on the source User.
   */
  private static List<String> querySourceUserPermissions(
    Id sourceUserId,
    Set<String> fieldNames
  ) {
    List<String> enabledFields = new List<String>();
    if (fieldNames == null || fieldNames.isEmpty()) {
      return enabledFields;
    }

    List<String> selectFields = new List<String>(fieldNames);
    String soql =
      'SELECT ' +
      String.join(selectFields, ', ') +
      ' FROM User WHERE Id = :sourceUserId LIMIT 1';
    List<SObject> rows = Database.queryWithBinds(
      soql,
      new Map<String, Object>{ 'sourceUserId' => sourceUserId },
      AccessLevel.USER_MODE
    );
    if (rows.isEmpty()) {
      return enabledFields;
    }

    SObject source = rows[0];
    for (String fieldName : selectFields) {
      if (source.get(fieldName) == true) {
        enabledFields.add(fieldName);
      }
    }
    return enabledFields;
  }

  /**
   * Filters requested UserPermissions* field names against the createable Schema allowlist.
   * @param requestedFields Field API names submitted by the LWC.
   * @return Deduplicated Set of valid createable UserPermissions* field API names.
   */
  private static Set<String> extractValidUserPermissions(
    List<String> requestedFields
  ) {
    Set<String> validFields = new Set<String>();
    if (requestedFields == null || requestedFields.isEmpty()) {
      return validFields;
    }

    Set<String> allowed = describeUserPermissionFields().keySet();
    for (String fieldName : requestedFields) {
      if (String.isNotBlank(fieldName) && allowed.contains(fieldName)) {
        validFields.add(fieldName);
      }
    }
    return validFields;
  }

  /**
   * Builds the in-memory User record via DataFactory from the CloneUserRequest.
   * @param request Validated clone request.
   * @param userPermissionFields Validated UserPermissions* field API names to enable.
   * @return Unsaved User SObject ready for insert.
   */
  private static User buildUserRecord(
    CloneUserRequest request,
    Set<String> userPermissionFields
  ) {
    User templateUser = new User(
      FirstName = request.firstName,
      LastName = request.lastName.trim(),
      Email = request.email.trim(),
      Username = request.username.trim(),
      Alias = request.alias.trim().left(8),
      CommunityNickname = request.communityNickname.trim().left(40),
      Title = request.title,
      Department = request.department,
      CompanyName = request.companyName,
      Division = request.division,
      ProfileId = request.profileId,
      UserRoleId = request.userRoleId,
      TimeZoneSidKey = request.timeZoneSidKey,
      LocaleSidKey = request.localeSidKey,
      EmailEncodingKey = request.emailEncodingKey,
      LanguageLocaleKey = request.languageLocaleKey,
      IsActive = request.isActive == null ? true : request.isActive
    );
    for (String fieldName : userPermissionFields) {
      templateUser.put(fieldName, true);
    }
    return (User) DataFactory.create(templateUser);
  }

  /**
   * Inserts PermissionSetLicenseAssign records for the newly created User.
   * @param newUserId Id of the newly inserted User.
   * @param licenseIds Selected PermissionSetLicense Ids.
   * @return Number of license assignments inserted.
   */
  private static Integer insertPermissionSetLicenses(
    Id newUserId,
    List<Id> licenseIds
  ) {
    Set<Id> uniqueIds = toUniqueIdSet(licenseIds);
    if (uniqueIds.isEmpty()) {
      return 0;
    }

    List<SObject> templates = new List<SObject>();
    for (Id licenseId : uniqueIds) {
      templates.add(
        new PermissionSetLicenseAssign(
          AssigneeId = newUserId,
          PermissionSetLicenseId = licenseId
        )
      );
    }

    List<SObject> recordsToInsert = DataFactory.create(templates);
    insert as user recordsToInsert;
    return recordsToInsert.size();
  }

  /**
   * Inserts PermissionSetAssignment records for selected Permission Sets and Permission Set Groups.
   * @param newUserId Id of the newly inserted User.
   * @param permissionSetIds Selected PermissionSet Ids.
   * @param permissionSetGroupIds Selected PermissionSetGroup Ids.
   * @return Counts of Permission Sets and Permission Set Groups assigned.
   */
  private static AssignmentCounts insertPermissionAssignments(
    Id newUserId,
    List<Id> permissionSetIds,
    List<Id> permissionSetGroupIds
  ) {
    Set<Id> uniquePsIds = toUniqueIdSet(permissionSetIds);
    Set<Id> uniquePsgIds = toUniqueIdSet(permissionSetGroupIds);
    AssignmentCounts counts = new AssignmentCounts();
    counts.permissionSetCount = uniquePsIds.size();
    counts.permissionSetGroupCount = uniquePsgIds.size();

    if (uniquePsIds.isEmpty() && uniquePsgIds.isEmpty()) {
      return counts;
    }

    List<SObject> templates = new List<SObject>();
    for (Id psId : uniquePsIds) {
      templates.add(
        new PermissionSetAssignment(
          AssigneeId = newUserId,
          PermissionSetId = psId
        )
      );
    }
    for (Id psgId : uniquePsgIds) {
      templates.add(
        new PermissionSetAssignment(
          AssigneeId = newUserId,
          PermissionSetGroupId = psgId
        )
      );
    }

    List<SObject> recordsToInsert = DataFactory.create(templates);
    insert as user recordsToInsert;
    return counts;
  }

  /**
   * Inserts GroupMember records for selected Public Groups and Queues.
   * @param newUserId Id of the newly inserted User.
   * @param publicGroupIds Selected Public Group Ids.
   * @param queueIds Selected Queue Ids.
   * @return Counts of Public Groups and Queues assigned.
   */
  private static GroupCounts insertGroupMembers(
    Id newUserId,
    List<Id> publicGroupIds,
    List<Id> queueIds
  ) {
    Set<Id> uniquePublicIds = toUniqueIdSet(publicGroupIds);
    Set<Id> uniqueQueueIds = toUniqueIdSet(queueIds);
    GroupCounts counts = new GroupCounts();
    counts.publicGroupCount = uniquePublicIds.size();
    counts.queueCount = uniqueQueueIds.size();

    Set<Id> allGroupIds = new Set<Id>();
    allGroupIds.addAll(uniquePublicIds);
    allGroupIds.addAll(uniqueQueueIds);
    if (allGroupIds.isEmpty()) {
      return counts;
    }

    List<SObject> templates = new List<SObject>();
    for (Id groupId : allGroupIds) {
      templates.add(
        new GroupMember(GroupId = groupId, UserOrGroupId = newUserId)
      );
    }

    List<SObject> recordsToInsert = DataFactory.create(templates);
    insert as user recordsToInsert;
    return counts;
  }

  /**
   * Converts a nullable List of Ids into a Set without null elements.
   * @param rawIds Input list of Ids, may be null or contain nulls.
   * @return Deduplicated Set of non-null Ids.
   */
  private static Set<Id> toUniqueIdSet(List<Id> rawIds) {
    Set<Id> result = new Set<Id>();
    if (rawIds == null) {
      return result;
    }
    for (Id item : rawIds) {
      if (item != null) {
        result.add(item);
      }
    }
    return result;
  }

  /**
   * Formats a User's display name from first and last name.
   * @param firstName Optional first name.
   * @param lastName Required last name.
   * @return Trimmed full name.
   */
  private static String formatFullName(String firstName, String lastName) {
    return String.isBlank(firstName)
      ? lastName.trim()
      : firstName.trim() + ' ' + lastName.trim();
  }

  /**
   * Joins error messages from a failed Database.SaveResult.
   * @param saveResult Failed SaveResult instance.
   * @return Combined human-readable error message.
   */
  private static String extractSaveErrors(Database.SaveResult saveResult) {
    List<String> messages = new List<String>();
    for (Database.Error err : saveResult.getErrors()) {
      messages.add(err.getMessage());
    }
    return messages.isEmpty()
      ? 'Unable to create User.'
      : String.join(messages, ' ');
  }

  /**
   * Creates an AuraHandledException with its message explicitly set for LWC consumption.
   * @param message User-facing error message.
   * @return Configured AuraHandledException.
   */
  private static AuraHandledException buildAuraException(String message) {
    AuraHandledException ex = new AuraHandledException(message);
    ex.setMessage(message);
    return ex;
  }

  /**
   * Internal counter for Permission Set and Permission Set Group inserts.
   */
  private class AssignmentCounts {
    public Integer permissionSetCount = 0;
    public Integer permissionSetGroupCount = 0;
  }

  /**
   * Internal counter for Public Group and Queue inserts.
   */
  private class GroupCounts {
    public Integer publicGroupCount = 0;
    public Integer queueCount = 0;
  }

  /**
   * Label/value pair for combobox and dual-listbox options.
   */
  public class OptionItem implements Comparable {
    @AuraEnabled
    public String label;
    @AuraEnabled
    public String value;

    /**
     * Constructs an OptionItem.
     * @param label Display label.
     * @param value Option value or record Id.
     */
    public OptionItem(String label, String value) {
      this.label = label;
      this.value = value;
    }

    /**
     * Compares OptionItems alphabetically by label (case-insensitive).
     * @param compareTo Other OptionItem instance.
     * @return Negative, zero, or positive sort order value.
     */
    public Integer compareTo(Object compareTo) {
      OptionItem other = (OptionItem) compareTo;
      String thisLabel = this.label == null ? '' : this.label.toLowerCase();
      String otherLabel = other?.label == null ? '' : other.label.toLowerCase();
      return thisLabel.compareTo(otherLabel);
    }
  }

  /**
   * Serializable subset of source User fields displayed and cloned by the LWC.
   */
  public class SourceUserDetail {
    @AuraEnabled
    public Id id;
    @AuraEnabled
    public String name;
    @AuraEnabled
    public String username;
    @AuraEnabled
    public String email;
    @AuraEnabled
    public String title;
    @AuraEnabled
    public String department;
    @AuraEnabled
    public String companyName;
    @AuraEnabled
    public String division;
    @AuraEnabled
    public Id profileId;
    @AuraEnabled
    public String profileName;
    @AuraEnabled
    public Id userRoleId;
    @AuraEnabled
    public String userRoleName;
    @AuraEnabled
    public String timeZoneSidKey;
    @AuraEnabled
    public String localeSidKey;
    @AuraEnabled
    public String emailEncodingKey;
    @AuraEnabled
    public String languageLocaleKey;
    @AuraEnabled
    public Boolean isActive;

    /**
     * Constructs a SourceUserDetail from a queried User SObject.
     * @param source Queried User record.
     */
    public SourceUserDetail(User source) {
      this.id = source.Id;
      this.name = source.Name;
      this.username = source.Username;
      this.email = source.Email;
      this.title = source.Title;
      this.department = source.Department;
      this.companyName = source.CompanyName;
      this.division = source.Division;
      this.profileId = source.ProfileId;
      this.profileName = source.Profile?.Name;
      this.userRoleId = source.UserRoleId;
      this.userRoleName = source.UserRole?.Name;
      this.timeZoneSidKey = source.TimeZoneSidKey;
      this.localeSidKey = source.LocaleSidKey;
      this.emailEncodingKey = source.EmailEncodingKey;
      this.languageLocaleKey = source.LanguageLocaleKey;
      this.isActive = source.IsActive;
    }
  }

  /**
   * Initial payload returned to the userClone LWC when a source User is selected.
   */
  public class CloneInitData {
    @AuraEnabled
    public String sandboxName;
    @AuraEnabled
    public SourceUserDetail sourceUser;
    @AuraEnabled
    public List<OptionItem> profiles;
    @AuraEnabled
    public List<OptionItem> roles;
    @AuraEnabled
    public List<OptionItem> timeZones;
    @AuraEnabled
    public List<OptionItem> locales;
    @AuraEnabled
    public List<OptionItem> languages;
    @AuraEnabled
    public List<OptionItem> emailEncodings;
    @AuraEnabled
    public List<OptionItem> availableUserPermissions;
    @AuraEnabled
    public List<OptionItem> availablePermissionSets;
    @AuraEnabled
    public List<OptionItem> availablePermissionSetGroups;
    @AuraEnabled
    public List<OptionItem> availablePublicGroups;
    @AuraEnabled
    public List<OptionItem> availableQueues;
    @AuraEnabled
    public List<OptionItem> availablePermissionSetLicenses;
    @AuraEnabled
    public List<String> sourceUserPermissionFields;
    @AuraEnabled
    public List<Id> sourcePermissionSetIds;
    @AuraEnabled
    public List<Id> sourcePermissionSetGroupIds;
    @AuraEnabled
    public List<Id> sourcePublicGroupIds;
    @AuraEnabled
    public List<Id> sourceQueueIds;
    @AuraEnabled
    public List<Id> sourcePermissionSetLicenseIds;
  }

  /**
   * Input payload submitted by the userClone LWC to create the cloned User and assignments.
   */
  public class CloneUserRequest {
    @AuraEnabled
    public String firstName { get; set; }
    @AuraEnabled
    public String lastName { get; set; }
    @AuraEnabled
    public String email { get; set; }
    @AuraEnabled
    public String username { get; set; }
    @AuraEnabled
    public String alias { get; set; }
    @AuraEnabled
    public String communityNickname { get; set; }
    @AuraEnabled
    public String title { get; set; }
    @AuraEnabled
    public String department { get; set; }
    @AuraEnabled
    public String companyName { get; set; }
    @AuraEnabled
    public String division { get; set; }
    @AuraEnabled
    public Id profileId { get; set; }
    @AuraEnabled
    public Id userRoleId { get; set; }
    @AuraEnabled
    public String timeZoneSidKey { get; set; }
    @AuraEnabled
    public String localeSidKey { get; set; }
    @AuraEnabled
    public String emailEncodingKey { get; set; }
    @AuraEnabled
    public String languageLocaleKey { get; set; }
    @AuraEnabled
    public Boolean isActive { get; set; }
    @AuraEnabled
    public Boolean sendResetPassword { get; set; }
    @AuraEnabled
    public List<String> userPermissionFields { get; set; }
    @AuraEnabled
    public List<Id> permissionSetIds { get; set; }
    @AuraEnabled
    public List<Id> permissionSetGroupIds { get; set; }
    @AuraEnabled
    public List<Id> publicGroupIds { get; set; }
    @AuraEnabled
    public List<Id> queueIds { get; set; }
    @AuraEnabled
    public List<Id> permissionSetLicenseIds { get; set; }
  }

  /**
   * Result payload returned after successfully cloning a User.
   */
  public class CloneResult {
    @AuraEnabled
    public Id userId;
    @AuraEnabled
    public String username;
    @AuraEnabled
    public String fullName;
    @AuraEnabled
    public Integer userPermissionCount;
    @AuraEnabled
    public Integer permissionSetCount;
    @AuraEnabled
    public Integer permissionSetGroupCount;
    @AuraEnabled
    public Integer publicGroupCount;
    @AuraEnabled
    public Integer queueCount;
    @AuraEnabled
    public Integer permissionSetLicenseCount;
  }
}
