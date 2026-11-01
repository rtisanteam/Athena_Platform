/*  AthenaCE - ISO 27001 audit-based groups, and default group per question.

    Groups follow how an ISO 27001 audit hands questions to departments. Each library question carries a default
    group name (pbqGroupName); copying a playbook to an organisation (CopyL2C v1.7) gives the organisation any
    missing default groups and assigns each collection question to its matching group.

    Default groups (/System keywords, category DefaultGroup) and the audit roles they cover:
      Executive            Top Management
      Security             CISO, ISMS Manager
      Security Operations  Security Ops Lead
      IT                   IT Manager
      Development          Dev Lead
      HR                   HR Manager
      Facilities           Facilities Manager
      Legal & Privacy      Legal / DPO
      Procurement          Procurement Lead
      Operations           BC Manager, PMO Lead
      Internal Audit       Internal Auditor
      Finance              (no ISO 27001 questions - kept for other checklists)

    Schema (appended to base + Transactions_ tables in the same order):
      PlayBooks_Library_Questions.pbqGroupName      varchar(60)  default group for the question
      PlayBooks_Collection_Questions.pbqGroupName   varchar(60)  copied from the library
    Existing library / collection questions are backfilled from their workflow Responsible role.

    ACE.Groups_Manage v1.1 adds:
      'ASSIGNDEFAULTS' @inCollectionID   reset every question in a collection to its default group
                                          (overrides made with ASSIGN are replaced)
    Seeding: every organisation gets any missing default groups; collection questions and workbook questions
    with no group yet are given their default (existing assignments are left alone).
    Safe to re-run.
*/
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

---------------------------------------------------------------------------------------------- default groups
DECLARE @SysOrg varchar(20) = ACE.GETOrganisationID('GETID', '/System'),
        @Active varchar(20) = ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active');
DECLARE @G TABLE (kName varchar(50), kDescription varchar(50), kOrder int);
INSERT INTO @G VALUES
    ('Executive',           'Top management: leadership, resources, review',  1),
    ('Security',            'ISMS management, policy, risk and SoA',           2),
    ('Security Operations', 'Monitoring, incidents, malware, vulnerabilities', 3),
    ('IT',                  'Infrastructure, access, networks, backup',        4),
    ('Development',         'Secure development, testing and change',          5),
    ('HR',                  'Screening, contracts, competence, awareness',     6),
    ('Facilities',          'Physical security and premises',                  7),
    ('Legal & Privacy',     'Legal, regulatory, privacy and records',          8),
    ('Procurement',         'Suppliers and cloud services',                    9),
    ('Operations',          'Business continuity and projects',               10),
    ('Internal Audit',      'Internal audit and independent review',          11),
    ('Finance',             'Finance team',                                   12);

UPDATE k SET kDescription = g.kDescription, kOrder = g.kOrder, Modified = GETDATE(), ModifiedBy = 'System'
FROM   ACE.Keywords k JOIN @G g ON g.kName = k.kName
WHERE  k.OrganisationsID = @SysOrg AND k.kCategoryName = 'DefaultGroup'
AND    (ISNULL(k.kDescription, '') <> g.kDescription OR ISNULL(k.kOrder, 0) <> g.kOrder);

INSERT INTO ACE.Keywords (OrganisationsID, StatusID, kFieldName, kCategoryName, kName, kDescription, kOrder, Created, CreatedBy)
SELECT @SysOrg, @Active, 'Groups.gName', 'DefaultGroup', g.kName, g.kDescription, g.kOrder, GETDATE(), 'System'
FROM   @G g
WHERE  NOT EXISTS (SELECT 1 FROM ACE.Keywords k WHERE k.OrganisationsID = @SysOrg AND k.kCategoryName = 'DefaultGroup' AND k.kName = g.kName);

-- keep existing organisations' group descriptions in step
UPDATE gr SET gDescription = g.kDescription, Modified = GETDATE(), ModifiedBy = 'System'
FROM   ACE.Groups gr JOIN @G g ON g.kName = gr.gName
WHERE  ISNULL(gr.gDescription, '') IN ('', 'Finance team', 'Operations team', 'Information security team')
AND    ISNULL(gr.gDescription, '') <> g.kDescription;
GO

---------------------------------------------------------------------------------------------- default group per question
IF COL_LENGTH('ACE.PlayBooks_Library_Questions', 'pbqGroupName') IS NULL
    ALTER TABLE ACE.PlayBooks_Library_Questions ADD pbqGroupName varchar(60) NULL;
IF COL_LENGTH('ACE.Transactions_PlayBooks_Library_Questions', 'pbqGroupName') IS NULL
    ALTER TABLE ACE.Transactions_PlayBooks_Library_Questions ADD pbqGroupName varchar(60) NULL;
IF COL_LENGTH('ACE.PlayBooks_Collection_Questions', 'pbqGroupName') IS NULL
    ALTER TABLE ACE.PlayBooks_Collection_Questions ADD pbqGroupName varchar(60) NULL;
IF COL_LENGTH('ACE.Transactions_PlayBooks_Collection_Questions', 'pbqGroupName') IS NULL
    ALTER TABLE ACE.Transactions_PlayBooks_Collection_Questions ADD pbqGroupName varchar(60) NULL;
GO

DECLARE @RoleGroup TABLE (Role varchar(20) PRIMARY KEY, GroupName varchar(60));
INSERT INTO @RoleGroup VALUES
    ('Top Management', 'Executive'),       ('CISO', 'Security'),               ('ISMS Manager', 'Security'),
    ('Security Ops Lead', 'Security Operations'), ('IT Manager', 'IT'),        ('Dev Lead', 'Development'),
    ('HR Manager', 'HR'),                  ('Facilities Manager', 'Facilities'), ('Legal / DPO', 'Legal & Privacy'),
    ('Procurement Lead', 'Procurement'),   ('BC Manager', 'Operations'),       ('PMO Lead', 'Operations'),
    ('Internal Auditor', 'Internal Audit');

UPDATE q SET pbqGroupName = rg.GroupName
FROM   ACE.PlayBooks_Library_Questions q
JOIN   ACE.PlayBooks_Library_Questions_Workflows w ON w.PlayBooks_Library_QuestionsID = q.PlayBooks_Library_QuestionsID
JOIN   @RoleGroup rg ON rg.Role = w.pbqwResponsible
WHERE  q.pbqGroupName IS NULL;
PRINT CONCAT('Library questions given a default group: ', @@ROWCOUNT);

UPDATE q SET pbqGroupName = rg.GroupName
FROM   ACE.PlayBooks_Collection_Questions q
JOIN   ACE.PlayBooks_Collection_Questions_Workflows w ON w.PlayBooks_Collection_QuestionsID = q.PlayBooks_Collection_QuestionsID
JOIN   @RoleGroup rg ON rg.Role = w.pbqwResponsible
WHERE  q.pbqGroupName IS NULL;
PRINT CONCAT('Collection questions given a default group: ', @@ROWCOUNT);
GO

CREATE OR ALTER PROCEDURE ACE.Groups_Manage (
        @inCmd          varchar(20),
        @inOrg          varchar(100)  = null,   -- OrganisationsID or '/Name'
        @inGroup        varchar(60)   = null,   -- group name or GroupsID ('' = unassign for ASSIGN / ASSIGNWORKBOOK)
        @inDescription  varchar(400)  = null,
        @inUser         varchar(60)   = null,   -- UsersID or email address
        @inRACI         char(1)       = null,   -- R, A, C or I
        @inCollectionID varchar(20)   = null,
        @inWorkbookID   varchar(20)   = null,
        @inSections     varchar(1000) = null,
        @inCategories   varchar(1000) = null,
        @inReferences   varchar(4000) = null,
        @inBy           varchar(20)   = 'System'
)
as

/*----------  testing code
    exec ACE.Groups_Manage 'SETUPORG',  @inOrg = '/ACEDemo'
    exec ACE.Groups_Manage 'ADDMEMBER', @inOrg = '/ACEDemo', @inGroup = 'Security', @inUser = 'someone@acedemo.example', @inRACI = 'R'
    exec ACE.Groups_Manage 'ASSIGN',    @inCollectionID = 'TZJ4U595082421', @inGroup = 'Security', @inSections = 'A.5, A.8'
    exec ACE.Groups_Manage 'ASSIGNDEFAULTS', @inCollectionID = 'TZJ4U595082421'
    exec ACE.Groups_Manage 'ASSIGNWORKBOOK', @inWorkbookID = 'TZJ4V020736111', @inGroup = 'Operations', @inReferences = 'A.5.30'
    select * from ACE.Groups_Members_View
*/

--[ChangeLog
--[Version          Date        Author          Description
--[1.0              01/11/26    Rab / Claude    Initial release
--[1.1              01/11/26    Rab / Claude    ASSIGNDEFAULTS: reset a collection to each question's default group

set nocount on
set xact_abort on

declare     @OrgID          varchar(20),
            @GroupID        nvarchar(20),
            @GroupName      varchar(60),
            @UserID         nvarchar(20),
            @Active         varchar(20)     =   ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active'),
            @Now            datetime        =   getdate(),
            @Rows           int

---------------------------------------------------------------------------------------------- organisation
if @inCmd in ('SETUPORG', 'ADDGROUP', 'ADDMEMBER', 'REMOVEMEMBER') BEGIN
    select @OrgID = ACE.GETOrganisationID('GETID', @inOrg)
    if @OrgID is null BEGIN raiserror('Organisation %s not found.', 16, 1, @inOrg); return 1; END
END
else if @inCmd in ('ASSIGN', 'ASSIGNDEFAULTS') BEGIN
    select @OrgID = OrganisationsID from ACE.Playbooks_Collection where Playbooks_CollectionID = @inCollectionID
    if @OrgID is null BEGIN raiserror('Collection %s not found.', 16, 1, @inCollectionID); return 1; END
END
else if @inCmd = 'ASSIGNWORKBOOK' BEGIN
    select @OrgID = OrganisationsID from ACE.Workbooks where WorkbooksID = @inWorkbookID
    if @OrgID is null BEGIN raiserror('Workbook %s not found.', 16, 1, @inWorkbookID); return 1; END
END
else BEGIN
    raiserror('Unknown command %s - use SETUPORG, ADDGROUP, ADDMEMBER, REMOVEMEMBER, ASSIGN, ASSIGNDEFAULTS or ASSIGNWORKBOOK.', 16, 1, @inCmd)
    return 1
END

---------------------------------------------------------------------------------------------- group (except SETUPORG / ADDGROUP / unassign)
if @inCmd not in ('SETUPORG', 'ADDGROUP', 'ASSIGNDEFAULTS') and not (@inCmd like 'ASSIGN%' and @inGroup = '') BEGIN
    select  @GroupID = GroupsID, @GroupName = gName
    from    ACE.Groups
    where   OrganisationsID = @OrgID and ( gName = @inGroup or GroupsID = @inGroup )
    if @GroupID is null BEGIN raiserror('Group "%s" not found in this organisation.', 16, 1, @inGroup); return 1; END
END

---------------------------------------------------------------------------------------------- SETUPORG
if @inCmd = 'SETUPORG' BEGIN
    insert into ACE.Groups (StatusID, OrganisationsID, gName, gDescription, Created, CreatedBy)
    select  @Active, @OrgID, k.kName, k.kDescription, @Now, @inBy
    from    ACE.Keywords k
    where   k.OrganisationsID = ACE.GETOrganisationID('GETID', '/System')
    and     k.kCategoryName   = 'DefaultGroup'
    and     not exists (select 1 from ACE.Groups g where g.OrganisationsID = @OrgID and g.gName = k.kName)
    order by k.kOrder

    select GroupsID, gName, gDescription from ACE.Groups where OrganisationsID = @OrgID order by ID
END

---------------------------------------------------------------------------------------------- ADDGROUP
if @inCmd = 'ADDGROUP' BEGIN
    if isnull(trim(@inGroup), '') = '' BEGIN raiserror('@inGroup (the new group name) is required.', 16, 1); return 1; END
    if exists (select 1 from ACE.Groups where OrganisationsID = @OrgID and gName = trim(@inGroup)) BEGIN
        raiserror('Group "%s" already exists in this organisation.', 16, 1, @inGroup); return 1;
    END
    insert into ACE.Groups (StatusID, OrganisationsID, gName, gDescription, Created, CreatedBy)
    values (@Active, @OrgID, trim(@inGroup), @inDescription, @Now, @inBy)

    select GroupsID, gName, gDescription from ACE.Groups where OrganisationsID = @OrgID and gName = trim(@inGroup)
END

---------------------------------------------------------------------------------------------- ADDMEMBER / REMOVEMEMBER
if @inCmd in ('ADDMEMBER', 'REMOVEMEMBER') BEGIN
    select  @UserID = UsersID
    from    ACE.Users
    where   OrganisationsID = @OrgID and ( UsersID = @inUser or uEmailAddress = @inUser )
    if @UserID is null BEGIN raiserror('User %s not found in this organisation.', 16, 1, @inUser); return 1; END
END

if @inCmd = 'ADDMEMBER' BEGIN
    if @inRACI is null or @inRACI not in ('R','A','C','I') BEGIN raiserror('@inRACI must be R, A, C or I.', 16, 1); return 1; END

    if @inRACI = 'A' and exists (select 1 from ACE.Groups_Members where GroupsID = @GroupID and gmRACI = 'A' and UsersID <> @UserID) BEGIN
        declare @CurrentA varchar(100) = ( select top 1 coalesce(nullif(u.uFullName, ''), u.uFirstName + ' ' + u.uLastName)
                                           from ACE.Groups_Members m join ACE.Users u on u.UsersID = m.UsersID
                                           where m.GroupsID = @GroupID and m.gmRACI = 'A' )
        raiserror('Group "%s" already has an Accountable member (%s). Change their role first.', 16, 1, @GroupName, @CurrentA)
        return 1
    END

    if exists (select 1 from ACE.Groups_Members where GroupsID = @GroupID and UsersID = @UserID)
        update  ACE.Groups_Members
        set     gmRACI = @inRACI, Modified = @Now, ModifiedBy = @inBy
        where   GroupsID = @GroupID and UsersID = @UserID and gmRACI <> @inRACI
    else
        insert into ACE.Groups_Members (StatusID, OrganisationsID, GroupsID, UsersID, gmRACI, Created, CreatedBy)
        values (@Active, @OrgID, @GroupID, @UserID, @inRACI, @Now, @inBy)

    select * from ACE.Groups_Members_View where GroupsID = @GroupID order by RACIOrder, MemberName
END

if @inCmd = 'REMOVEMEMBER' BEGIN
    delete ACE.Groups_Members where GroupsID = @GroupID and UsersID = @UserID
    if @@rowcount = 0 BEGIN raiserror('User %s is not a member of group "%s".', 16, 1, @inUser, @GroupName); return 1; END

    select * from ACE.Groups_Members_View where GroupsID = @GroupID order by RACIOrder, MemberName
END

---------------------------------------------------------------------------------------------- ASSIGN / ASSIGNWORKBOOK
if @inCmd in ('ASSIGN', 'ASSIGNWORKBOOK') BEGIN

    -- candidate questions: Rowkey = collection question ID (ASSIGN) or workbook assignment ID (ASSIGNWORKBOOK)
    declare @Q      table ( RowKey nvarchar(20) primary key, CollectionQuestionID nvarchar(20), Section varchar(60), SectionCode varchar(60), Reference varchar(10) )
    declare @QCat   table ( RowKey nvarchar(20), Category varchar(4000) )
    declare @Wanted table ( Kind char(1), Token varchar(200), Ord int, primary key (Kind, Token) )
    declare @Hit    table ( RowKey nvarchar(20) primary key )
    declare @Unknown varchar(4000)

    if @inCmd = 'ASSIGN'
        insert into @Q
        select  PlayBooks_Collection_QuestionsID, PlayBooks_Collection_QuestionsID, pbqSection,
                left(pbqSection, charindex(' ', pbqSection + ' ') - 1), pbqQNumber
        from    ACE.PlayBooks_Collection_Questions
        where   Playbooks_CollectionID = @inCollectionID
    else
        insert into @Q
        select  Workbooks_AssignmentsID, PlayBooks_Collection_QuestionsID, pbqSection,
                left(pbqSection, charindex(' ', pbqSection + ' ') - 1), pbqQReference
        from    ACE.Workbooks_Assignments
        where   WorkbooksID = @inWorkbookID

    insert into @QCat
    select  q.RowKey, c.pbqcCategoryName
    from    @Q q
    join    ACE.PlayBooks_Collection_Questions_Categories c on c.PlayBooks_Collection_QuestionsID = q.CollectionQuestionID

    insert into @Wanted
    select  'S', trim(value), min(ordinal) from string_split(@inSections,   ',', 1) where trim(value) <> '' group by trim(value)
    union all
    select  'C', trim(value), min(ordinal) from string_split(@inCategories, ',', 1) where trim(value) <> '' group by trim(value)
    union all
    select  'R', trim(value), min(ordinal) from string_split(@inReferences, ',', 1) where trim(value) <> '' group by trim(value)

    select  @Unknown    =   string_agg(  case w.Kind when 'S' then 'section ' when 'C' then 'category ' else 'reference ' end + w.Token, ', ')
                            within group (order by w.Kind desc, w.Ord)
    from    @Wanted w
    where   ( w.Kind = 'S' and not exists (select 1 from @Q    q where w.Token in (q.Section, q.SectionCode)) )
    or      ( w.Kind = 'C' and not exists (select 1 from @QCat c where c.Category  = w.Token) )
    or      ( w.Kind = 'R' and not exists (select 1 from @Q    q where q.Reference = w.Token) )

    if @Unknown is not null BEGIN raiserror('Not found: %s.', 16, 1, @Unknown); return 1; END

    insert into @Hit
    select  q.RowKey
    from    @Q q
    where   ( not exists (select 1 from @Wanted where Kind = 'S')
              or exists  (select 1 from @Wanted w where w.Kind = 'S' and w.Token in (q.Section, q.SectionCode)) )
    and     ( not exists (select 1 from @Wanted where Kind = 'C')
              or exists  (select 1 from @Wanted w join @QCat c on c.Category = w.Token where w.Kind = 'C' and c.RowKey = q.RowKey) )
    and     ( not exists (select 1 from @Wanted where Kind = 'R')
              or exists  (select 1 from @Wanted w where w.Kind = 'R' and w.Token = q.Reference) )

    if not exists (select 1 from @Hit) BEGIN raiserror('No questions match all of the filters supplied.', 16, 1); return 1; END

    if @inCmd = 'ASSIGN'
        update  t
        set     GroupsID = @GroupID, Modified = @Now, ModifiedBy = @inBy
        from    ACE.PlayBooks_Collection_Questions t
        join    @Hit h on h.RowKey = t.PlayBooks_Collection_QuestionsID
        where   isnull(t.GroupsID, '') <> isnull(@GroupID, '')
    else
        update  t
        set     GroupsID = @GroupID, Modified = @Now, ModifiedBy = @inBy
        from    ACE.Workbooks_Assignments t
        join    @Hit h on h.RowKey = t.Workbooks_AssignmentsID
        where   isnull(t.GroupsID, '') <> isnull(@GroupID, '')
    select @Rows = @@rowcount

    select  AssignedGroup   =   isnull(@GroupName, '(unassigned)'),
            Matched         =   (select count(*) from @Hit),
            Changed         =   @Rows
END

---------------------------------------------------------------------------------------------- ASSIGNDEFAULTS
if @inCmd = 'ASSIGNDEFAULTS' BEGIN
    update  q
    set     GroupsID = g.GroupsID, Modified = @Now, ModifiedBy = @inBy
    from    ACE.PlayBooks_Collection_Questions q
    left join ACE.Groups g on g.OrganisationsID = @OrgID and g.gName = q.pbqGroupName
    where   q.Playbooks_CollectionID = @inCollectionID
    and     isnull(q.GroupsID, '') <> isnull(g.GroupsID, '')
    select  @Rows = @@rowcount

    select  AssignedGroup   =   isnull(g.gName, '(unassigned)'),
            Questions       =   count(*),
            ChangedTotal    =   @Rows
    from    ACE.PlayBooks_Collection_Questions q
    left join ACE.Groups g on g.GroupsID = q.GroupsID
    where   q.Playbooks_CollectionID = @inCollectionID
    group by g.gName
    order by min(q.pbqQOrder)
END

return 0
GO



CREATE OR ALTER PROCEDURE ACE.Playbooks_Library_Catalog_Manage (
        @inCmd      varchar(20),
        @inParm1        varchar(20)   = null,   -- REFRESH: n/a | CopyL2C: Playbooks_LibraryID | CopyC2W, List*: Playbooks_CollectionID
        @inParm2        varchar(100)  = null,   -- CopyL2C: target organisation (OrganisationsID or '/Name') | CopyC2W: workbook name
        @inParm3        varchar(60)   = null,   -- CopyL2C: collection name (defaults to the library pbName)
        @inDueDate      datetime      = null,   -- CopyC2W: workbook due date
        @inSections     varchar(1000) = null,   -- CopyC2W: comma-separated section codes / names      (null = no section filter)
        @inCategories   varchar(1000) = null,   -- CopyC2W: comma-separated category names            (null = no category filter)
        @inReferences   varchar(4000) = null    -- CopyC2W: comma-separated question references       (null = no reference filter)
)
as

/*----------  testing code
    select * from ACE.Playbooks_Library_Catalog
    select * from ACE.Playbooks_Collection
    select * from ACE.Workbooks

    exec ACE.Playbooks_Library_Catalog_Manage   'REFRESH'

    exec ACE.Playbooks_Library_Catalog_Manage   'CopyL2C',  'TZJ4U541826002', '/ACEDemo'

    exec ACE.Playbooks_Library_Catalog_Manage   'CopyC2W',  'TZJ4U595082421', 'ISO 27001 Readiness 2026', @inDueDate = '2026-12-31'

    exec ACE.Playbooks_Library_Catalog_Manage   'ListSections', 'TZJ4U595082421'

    exec ACE.Playbooks_Library_Catalog_Manage   'CopyC2W',  'TZJ4U595082421', 'People and physical review', @inSections = 'A.6, A.7'

    exec ACE.Playbooks_Library_Catalog_Manage   'ListCategories', 'TZJ4U595082421'

    exec ACE.Playbooks_Library_Catalog_Manage   'CopyC2W',  'TZJ4U595082421', 'Access controls', @inReferences = 'A.5.15, A.5.16, A.5.17, A.5.18, A.8.2, A.8.5'
*/

--[ChangeLog
--[Version          Date        Author          Description
--[1.0              01/01/23    Rab             Initial release version
--[1.1              31/10/26    Rab / Claude    CopyL2C: target organisation parameter, remapped question IDs,
--[                                             no longer clears other Collections, copies pbqQuestionPlain
--[1.2              31/10/26    Rab / Claude    CopyL2C records Playbooks_LibraryID on the collection.
--[                                             CopyC2W: builds a workbook for the collection's organisation,
--[                                             no longer clears other Workbooks or uses hard-coded IDs
--[1.3              31/10/26    Rab / Claude    CopyC2W: @inSections tailors a workbook to chosen sections
--[                                             (recorded in Workbooks.SectionFilter). New ListSections command.
--[1.4              31/10/26    Rab / Claude    CopyC2W: @inCategories and @inReferences filters (AND across lists,
--[                                             OR within a list), recorded on the workbook. New ListCategories command.
--[1.5              31/10/26    Rab / Claude    CopyL2C copies pbqrScore to the collection responses.
--[1.6              01/11/26    Rab / Claude    CopyC2W copies the question's group (GroupsID) onto the workbook.
--[1.7              01/11/26    Rab / Claude    CopyL2C copies pbqGroupName, creates missing default groups and
--[                                             assigns each collection question to its default group.

set nocount on

declare     @Cmd                        varchar(20),
            @LibraryItemID              varchar(20),
            @Item_CollectionID          varchar(20),
            @Item_WorkbookID            varchar(20),
            @TargetOrgID                varchar(20),
            @CollectionName             varchar(60),
            @CollectionVersion          varchar(10),
            @WorkbookName               varchar(100),
            @TotalQuestions             int,
            @Now                        datetime        = getdate()

select      @Cmd                    =   @inCmd,
            @LibraryItemID          =   @inParm1

---------------------------------------------------------------------------------------------------------------------- REFRESH
if  @Cmd    =   'REFRESH'  BEGIN  ---- Refresh the Library Catalog

    delete ACE.Playbooks_Library_Catalog

    insert into ACE.Playbooks_Library_Catalog
            (pbCmdID,           pbNewName,          Playbooks_LibraryID,        StatusID,
            pbname,             pbVersion,          pbDescription,
            pbQuestionsTotal,   pbResponsesTotal,   pbCategoriesTotal,              pbWorkflowsTotal
            )
    select  'pbCmdID'               =   cast(null as varchar(20)),
            'pbNewName'             =   trim(pbName) + ' New',
            Playbooks_LibraryID,
            StatusID,
            pbName,
            pbVersion,
            pbDescription,
            'pbQuestionsTotal'      =   (select count(*)  from ACE.Playbooks_Library_Questions pbq where pb.Playbooks_LibraryID =   pbq.Playbooks_LibraryID),
            'pbResponsesTotal'      =   cast( 0 as int),
            'pbCategoriesTotal'     =   cast( 0 as int),
            'pbWorkflowsTotal'      =   cast( 0 as int)

    from    ACE.Playbooks_Library pb

END ------Refresh the Library Catalog


---------------------------------------------------------------------------------------------------------------------- CopyL2C
if  @Cmd    =   'CopyL2C'  BEGIN  ----Library to Collection

    set xact_abort on

    if @LibraryItemID is null or @inParm2 is null BEGIN
        raiserror('CopyL2C needs a Playbooks_LibraryID and a target organisation (OrganisationsID or /Name).', 16, 1)
        return 1
    END

    select  @TargetOrgID    =   ACE.GETOrganisationID('GETID', @inParm2)
    if @TargetOrgID is null BEGIN
        raiserror('Target organisation %s not found.', 16, 1, @inParm2)
        return 1
    END

    select  @CollectionName     =   coalesce(@inParm3, pbName),
            @CollectionVersion  =   pbVersion
    from    ACE.Playbooks_Library
    where   Playbooks_LibraryID =   @LibraryItemID

    if @CollectionVersion is null BEGIN
        raiserror('Library playbook %s not found.', 16, 1, @LibraryItemID)
        return 1
    END

    if exists ( select 1 from ACE.Playbooks_Collection
                where OrganisationsID = @TargetOrgID and pbName = @CollectionName and pbVersion = @CollectionVersion ) BEGIN
        raiserror('Organisation %s already has a collection named "%s" version %s.', 16, 1, @inParm2, @CollectionName, @CollectionVersion)
        return 1
    END

    BEGIN TRAN

        ------------------------------------------------------------------------default groups for the organisation (if missing)
        insert into ACE.Groups (StatusID, OrganisationsID, gName, gDescription, Created, CreatedBy)
        select      k.StatusID, @TargetOrgID, k.kName, k.kDescription, @Now, 'System'
        from        ACE.Keywords k
        where       k.OrganisationsID   =   ACE.GETOrganisationID('GETID', '/System')
        and         k.kCategoryName     =   'DefaultGroup'
        and         not exists (select 1 from ACE.Groups g where g.OrganisationsID = @TargetOrgID and g.gName = k.kName)
        order by    k.kOrder

        ------------------------------------------------------------------------Playbooks_Collection (ID set by trigger)
        insert into ACE.Playbooks_Collection
                    (   StatusID,       OrganisationsID,    pbName,             pbVersion,      pbDescription,
                        Playbooks_LibraryID,                Created,            CreatedBy )
        select          StatusID,       @TargetOrgID,       @CollectionName,    pbVersion,      pbDescription,
                        Playbooks_LibraryID,                @Now,               'System'
        from        ACE.Playbooks_Library
        where       Playbooks_LibraryID     =   @LibraryItemID

        select      @Item_CollectionID      =   Playbooks_CollectionID
        from        ACE.Playbooks_Collection
        where       OrganisationsID =   @TargetOrgID
        and         pbName          =   @CollectionName
        and         pbVersion       =   @CollectionVersion

        ------------------------------------------------------------------------PlayBooks_Collection_Questions
        insert into ACE.PlayBooks_Collection_Questions
                    (   StatusID,       Playbooks_CollectionID,     pbqSection,     pbqSubSection,      pbqQOrder,
                        pbqQNumber,     pbqQuestion,                pbqQuestionDescription,             pbqQuestionPlain,
                        pbqGroupName,   GroupsID,
                        Created,        CreatedBy )
        select          lq.StatusID,    @Item_CollectionID,         lq.pbqSection,  lq.pbqSubSection,   lq.pbqQOrder,
                        lq.pbqQNumber,  lq.pbqQuestion,             lq.pbqQuestionDescription,          lq.pbqQuestionPlain,
                        lq.pbqGroupName,
                        ( select g.GroupsID from ACE.Groups g where g.OrganisationsID = @TargetOrgID and g.gName = lq.pbqGroupName ),
                        @Now,           'System'
        from        ACE.PlayBooks_Library_Questions lq
        where       lq.Playbooks_LibraryID  =   @LibraryItemID
        order by    pbqQOrder

        ------------------------------------------------------------------------map library question -> collection question
        declare @Map table ( LibraryQuestionID varchar(20) primary key, CollectionQuestionID varchar(20) not null )

        insert into @Map
        select      lq.PlayBooks_Library_QuestionsID, cq.PlayBooks_Collection_QuestionsID
        from        ACE.PlayBooks_Library_Questions     lq
        join        ACE.PlayBooks_Collection_Questions  cq
                on  cq.Playbooks_CollectionID   =   @Item_CollectionID
                and cq.pbqSection               =   lq.pbqSection
                and cq.pbqQOrder                =   lq.pbqQOrder
                and cq.pbqQNumber               =   lq.pbqQNumber
                and cq.pbqQuestion              =   lq.pbqQuestion
        where       lq.Playbooks_LibraryID      =   @LibraryItemID

        if (select count(*) from @Map) <> (select count(*) from ACE.PlayBooks_Library_Questions where Playbooks_LibraryID = @LibraryItemID) BEGIN
            rollback
            raiserror('Could not map every library question to its collection copy - nothing copied.', 16, 1)
            return 1
        END

        ------------------------------------------------------------------------PlayBooks_Collection_Questions_Responses
        insert into ACE.PlayBooks_Collection_Questions_Responses
                    (   StatusID,       PlayBooks_Collection_QuestionsID,   pbqrOrder,      pbqrResponse,
                        pbqrIsRequired, pbqrScore,      Created,            CreatedBy )
        select          r.StatusID,     m.CollectionQuestionID,             r.pbqrOrder,    r.pbqrResponse,
                        r.pbqrIsRequired, r.pbqrScore,  @Now,               'System'
        from        ACE.PlayBooks_Library_Questions_Responses r
        join        @Map m  on  m.LibraryQuestionID = r.PlayBooks_Library_QuestionsID

        ------------------------------------------------------------------------PlayBooks_Collection_Questions_Categories
        insert into ACE.PlayBooks_Collection_Questions_Categories
                    (   StatusID,       OrganisationsID,    PlayBooks_Collection_QuestionsID,   pbqcCategoryName,
                        Created,        CreatedBy )
        select          c.StatusID,     @TargetOrgID,       m.CollectionQuestionID,             c.pbqcCategoryName,
                        @Now,           'System'
        from        ACE.PlayBooks_Library_Questions_Categories c
        join        @Map m  on  m.LibraryQuestionID = c.PlayBooks_Library_QuestionsID

        ------------------------------------------------------------------------PlayBooks_Collection_Questions_Workflows
        insert into ACE.PlayBooks_Collection_Questions_Workflows
                    (   StatusID,       OrganisationsID,    PlayBooks_Collection_QuestionsID,   pbqwResponsible,
                        pbqwAccountable, pbqwCommunicated,  pbqwInformed,
                        Created,        CreatedBy )
        select          w.StatusID,     @TargetOrgID,       m.CollectionQuestionID,             w.pbqwResponsible,
                        w.pbqwAccountable, w.pbqwCommunicated, w.pbqwInformed,
                        @Now,           'System'
        from        ACE.PlayBooks_Library_Questions_Workflows w
        join        @Map m  on  m.LibraryQuestionID = w.PlayBooks_Library_QuestionsID

    COMMIT

    select  Playbooks_CollectionID  =   @Item_CollectionID,
            OrganisationsID         =   @TargetOrgID,
            pbName                  =   @CollectionName,
            pbVersion               =   @CollectionVersion,
            Questions               =   (select count(*) from @Map),
            Responses               =   (select count(*) from ACE.PlayBooks_Collection_Questions_Responses  x join @Map m on m.CollectionQuestionID = x.PlayBooks_Collection_QuestionsID),
            Categories              =   (select count(*) from ACE.PlayBooks_Collection_Questions_Categories x join @Map m on m.CollectionQuestionID = x.PlayBooks_Collection_QuestionsID),
            Workflows               =   (select count(*) from ACE.PlayBooks_Collection_Questions_Workflows  x join @Map m on m.CollectionQuestionID = x.PlayBooks_Collection_QuestionsID)

END ----Library to Collection

---------------------------------------------------------------------------------------------------------------------- ListSections
if  @Cmd    =   'ListSections'  BEGIN  ----Sections available for tailoring a workbook

    select      SectionCode     =   left(pbqSection, charindex(' ', pbqSection + ' ') - 1),
                pbqSection,
                Questions       =   count(*)
    from        ACE.PlayBooks_Collection_Questions
    where       Playbooks_CollectionID  =   @inParm1
    group by    pbqSection
    order by    min(pbqQOrder)

END ----Sections

---------------------------------------------------------------------------------------------------------------------- ListCategories
if  @Cmd    =   'ListCategories'  BEGIN  ----Categories available for tailoring a workbook

    select      c.pbqcCategoryName,
                Questions       =   count(*)
    from        ACE.PlayBooks_Collection_Questions              q
    join        ACE.PlayBooks_Collection_Questions_Categories   c   on  c.PlayBooks_Collection_QuestionsID = q.PlayBooks_Collection_QuestionsID
    where       q.Playbooks_CollectionID    =   @inParm1
    group by    c.pbqcCategoryName
    order by    min(q.pbqQOrder)

END ----Categories

---------------------------------------------------------------------------------------------------------------------- CopyC2W
if  @Cmd    =   'CopyC2W'  BEGIN  ----Collection to Workbook

    set xact_abort on

    select  @Item_CollectionID  =   @inParm1

    if @Item_CollectionID is null BEGIN
        raiserror('CopyC2W needs a Playbooks_CollectionID.', 16, 1)
        return 1
    END

    select  @TargetOrgID        =   OrganisationsID,
            @WorkbookName       =   coalesce(@inParm2, left(pbName, 49) + ' ' + convert(char(10), @Now, 23))
    from    ACE.Playbooks_Collection
    where   Playbooks_CollectionID  =   @Item_CollectionID

    if @TargetOrgID is null BEGIN
        raiserror('Collection %s not found.', 16, 1, @Item_CollectionID)
        return 1
    END

    if len(@WorkbookName) > 60 BEGIN
        raiserror('Workbook name must be 60 characters or fewer.', 16, 1)
        return 1
    END

    if exists ( select 1 from ACE.Workbooks
                where PlayBooks_CollectionID = @Item_CollectionID and OrganisationsID = @TargetOrgID and WorkBookName = @WorkbookName ) BEGIN
        raiserror('A workbook named "%s" already exists for this collection.', 16, 1, @WorkbookName)
        return 1
    END

    ------------------------------------------------------------------------choose questions
    -- S = section (code or full name), C = category name, R = question reference (pbqQNumber)
    declare @Wanted     table ( Kind char(1), Token varchar(200), Ord int, primary key (Kind, Token) )
    declare @Q          table ( QuestionID nvarchar(20) primary key, Section varchar(60), SectionCode varchar(60), Reference varchar(10), QOrder int )
    declare @QCat       table ( QuestionID nvarchar(20), Category varchar(4000) )
    declare @Selected   table ( QuestionID nvarchar(20) primary key )
    declare @Unknown            varchar(4000),
            @SectionFilter      varchar(1000),
            @CategoryFilter     varchar(1000),
            @ReferenceFilter    varchar(4000)

    insert into @Wanted
    select  'S', trim(value), min(ordinal) from string_split(@inSections,   ',', 1) where trim(value) <> '' group by trim(value)
    union all
    select  'C', trim(value), min(ordinal) from string_split(@inCategories, ',', 1) where trim(value) <> '' group by trim(value)
    union all
    select  'R', trim(value), min(ordinal) from string_split(@inReferences, ',', 1) where trim(value) <> '' group by trim(value)

    insert into @Q
    select  PlayBooks_Collection_QuestionsID, pbqSection, left(pbqSection, charindex(' ', pbqSection + ' ') - 1), pbqQNumber, pbqQOrder
    from    ACE.PlayBooks_Collection_Questions
    where   Playbooks_CollectionID  =   @Item_CollectionID

    insert into @QCat
    select  c.PlayBooks_Collection_QuestionsID, c.pbqcCategoryName
    from    ACE.PlayBooks_Collection_Questions_Categories c
    join    @Q q on q.QuestionID = c.PlayBooks_Collection_QuestionsID

    -- every entry must match something in this collection
    select  @Unknown    =   string_agg(  case w.Kind when 'S' then 'section ' when 'C' then 'category ' else 'reference ' end + w.Token, ', ')
                            within group (order by w.Kind desc, w.Ord)
    from    @Wanted w
    where   ( w.Kind = 'S' and not exists (select 1 from @Q    q where w.Token in (q.Section, q.SectionCode)) )
    or      ( w.Kind = 'C' and not exists (select 1 from @QCat c where c.Category  = w.Token) )
    or      ( w.Kind = 'R' and not exists (select 1 from @Q    q where q.Reference = w.Token) )

    if @Unknown is not null BEGIN
        raiserror('Not found in collection %s: %s. Use ListSections / ListCategories to see what is available.', 16, 1, @Item_CollectionID, @Unknown)
        return 1
    END

    -- OR within a list, AND across the lists supplied
    insert into @Selected
    select  q.QuestionID
    from    @Q q
    where   ( not exists (select 1 from @Wanted where Kind = 'S')
              or exists  (select 1 from @Wanted w where w.Kind = 'S' and w.Token in (q.Section, q.SectionCode)) )
    and     ( not exists (select 1 from @Wanted where Kind = 'C')
              or exists  (select 1 from @Wanted w join @QCat c on c.Category = w.Token where w.Kind = 'C' and c.QuestionID = q.QuestionID) )
    and     ( not exists (select 1 from @Wanted where Kind = 'R')
              or exists  (select 1 from @Wanted w where w.Kind = 'R' and w.Token = q.Reference) )

    select  @SectionFilter      =   string_agg(case when Kind = 'S' then Token end, ', ') within group (order by Ord),
            @CategoryFilter     =   string_agg(case when Kind = 'C' then Token end, ', ') within group (order by Ord),
            @ReferenceFilter    =   string_agg(case when Kind = 'R' then Token end, ', ') within group (order by Ord)
    from    @Wanted

    select  @TotalQuestions     =   count(*)    from    @Selected

    if @TotalQuestions = 0 BEGIN
        if exists (select 1 from @Wanted)
            raiserror('No questions in collection %s match all of the filters supplied.', 16, 1, @Item_CollectionID)
        else
            raiserror('Collection %s has no questions.', 16, 1, @Item_CollectionID)
        return 1
    END

    BEGIN TRAN

        ------------------------------------------------------------------------Workbooks (ID set by trigger)
        insert into ACE.Workbooks
                    (   StatusID,           OrganisationsID,        Playbooks_LibraryID,        PlayBooks_CollectionID,
                        WorkBookName,       pbDescription,
                        AssignedDate,       DueDate,                CompletionDate,
                        TotalQuestions,     CompletedQuestions,
                        SectionFilter,      CategoryFilter,         ReferenceFilter,
                        Created,            CreatedBy )
        select          StatusID,           OrganisationsID,        Playbooks_LibraryID,        Playbooks_CollectionID,
                        @WorkbookName,      pbDescription,
                        @Now,               @inDueDate,             null,
                        @TotalQuestions,    0,
                        @SectionFilter,     @CategoryFilter,        @ReferenceFilter,
                        @Now,               'System'
        from        ACE.Playbooks_Collection
        where       Playbooks_CollectionID  =   @Item_CollectionID

        select      @Item_WorkbookID        =   WorkbooksID
        from        ACE.Workbooks
        where       PlayBooks_CollectionID  =   @Item_CollectionID
        and         OrganisationsID         =   @TargetOrgID
        and         WorkBookName            =   @WorkbookName

        ------------------------------------------------------------------------Workbooks_Assignments
        insert into ACE.Workbooks_Assignments
                    (   StatusID,           OrganisationsID,            WorkbooksID,            PlayBooks_Collection_QuestionsID,
                        pbqSection,         pbqSubSection,              pbqQNumber,             pbqQReference,
                        pbqQuestion,        pbqQuestionDescription,     pbqQuestionPlain,
                        Fileupload,         MultiAnswer,                ChoiceAnswer,           GroupsID,
                        Created,            CreatedBy )
        select          StatusID,           @TargetOrgID,               @Item_WorkbookID,       PlayBooks_Collection_QuestionsID,
                        pbqSection,         pbqSubSection,              pbqQOrder,              pbqQNumber,
                        pbqQuestion,        pbqQuestionDescription,     pbqQuestionPlain,
                        null,               null,                       null,                   q.GroupsID,
                        @Now,               'System'
        from        ACE.PlayBooks_Collection_Questions q
        join        @Selected s on s.QuestionID = q.PlayBooks_Collection_QuestionsID
        where       q.Playbooks_CollectionID  =   @Item_CollectionID
        order by    q.pbqQOrder

    COMMIT

    select  WorkbooksID             =   @Item_WorkbookID,
            OrganisationsID         =   @TargetOrgID,
            WorkBookName            =   @WorkbookName,
            DueDate                 =   @inDueDate,
            SectionFilter           =   @SectionFilter,
            CategoryFilter          =   @CategoryFilter,
            ReferenceFilter         =   @ReferenceFilter,
            Assignments             =   (select count(*) from ACE.Workbooks_Assignments where WorkbooksID = @Item_WorkbookID)

END ----Collection to Workbook

return 0
GO



---------------------------------------------------------------------------------------------- seed existing organisations
DECLARE @org varchar(100), @names varchar(2000);
DECLARE @r TABLE (GroupsID nvarchar(20), gName varchar(60), gDescription varchar(400));
DECLARE orgs CURSOR LOCAL FAST_FORWARD FOR SELECT '/' + oName FROM ACE.Organisations WHERE oName <> 'System' AND ISNULL(oSchemaName, 'ACE') = 'ACE' ORDER BY ID;   -- organisations whose data lives in this schema
OPEN orgs; FETCH NEXT FROM orgs INTO @org;
WHILE @@FETCH_STATUS = 0 BEGIN
    DELETE @r;
    INSERT @r EXEC ACE.Groups_Manage 'SETUPORG', @inOrg = @org;
    SET @names = (SELECT STRING_AGG(gName, ', ') FROM @r);
    PRINT CONCAT(@org, ': ', @names);
    FETCH NEXT FROM orgs INTO @org;
END
CLOSE orgs; DEALLOCATE orgs;

-- questions with no group yet get their default (existing assignments are kept)
UPDATE q SET GroupsID = g.GroupsID, Modified = GETDATE(), ModifiedBy = 'System'
FROM   ACE.PlayBooks_Collection_Questions q
JOIN   ACE.Playbooks_Collection c ON c.Playbooks_CollectionID = q.Playbooks_CollectionID
JOIN   ACE.Groups g ON g.OrganisationsID = c.OrganisationsID AND g.gName = q.pbqGroupName
WHERE  q.GroupsID IS NULL;
PRINT CONCAT('Collection questions assigned to their default group: ', @@ROWCOUNT);

UPDATE a SET GroupsID = q.GroupsID, Modified = GETDATE(), ModifiedBy = 'System'
FROM   ACE.Workbooks_Assignments a
JOIN   ACE.PlayBooks_Collection_Questions q ON q.PlayBooks_Collection_QuestionsID = a.PlayBooks_Collection_QuestionsID
WHERE  a.GroupsID IS NULL AND q.GroupsID IS NOT NULL;
PRINT CONCAT('Workbook questions assigned from their collection: ', @@ROWCOUNT);
GO


