/*  AthenaCE - choice fields held in Keywords, and the remaining portal views.

    Every choice field is a Keywords list (kCategoryName = the list, kName = the stored value, kDescription = help text,
    kOrder = order, kSelectedValue = score where one applies, kRequiresDetail = a comment or evidence is required when
    the choice is made). /System keywords apply to everyone; an organisation's own keywords can extend a list.
      ResponseSet_Conformity       Fully conforms (100) / Partially conforms (50) / Does not conform (0)
      ResponseSet_Implementation   Fully implemented (100) / Partially implemented (50) / Not implemented (0) / Not applicable (no score)
      RACI                         R / A / C / I
      PartnerAccessLevel           Full / ReadOnly
      EvidenceKind                 Document / DataReport
      already lists: RecordState, OrgType, UserRole, InclusionBasis, DefaultGroup
    Questions' answers are linked to their keyword (pbqrKeywordsID on library and collection responses), so the keyword
    is the single place to change an answer's text, score or required flag:
      ACE.Keywords_Manage 'SETCHOICE', @inCategory, @inName [, @inNewName] [, @inDescription] [, @inOrder]
                          [, @inValue | @inClearValue = 1] [, @inRequiresDetail]
          updates (or adds) a choice; for ResponseSet_ lists every linked library / collection answer follows, and a new
          choice is added to every question using that set. Renaming is only allowed for ResponseSet_ choices (other
          lists' values are used by the code). Removing a choice is not supported (answers may use it).
      ACE.Keywords_Manage 'LIST', @inCategory   (portal: any signed-in user; SETCHOICE: Portal Admin)
    The ISO load script (02) now takes its answer sets from these keywords; CopyL2C (v2.0) copies the link.

    Portal views (session's organisation only):
      Portal_Choices            every choice list for drop-downs (System + the organisation's own keywords)
      Portal_Workbooks_Choices  the allowed answers for each workbook question, with score and required flag
      Portal_Groups             groups with members, Responsible / Accountable and assigned questions
      Portal_Workbooks          workbooks with dates, progress and tailoring
      Portal_Collections        the organisation's collections
      Portal_Evidence_Types     evidence types the portal can offer for upload
    CodeStore_Manage gets the security check and is denied to the portal.
    Safe to re-run.
*/
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

---------------------------------------------------------------------------------------------- columns
IF COL_LENGTH('ACE.Keywords', 'kRequiresDetail') IS NULL
    ALTER TABLE ACE.Keywords ADD kRequiresDetail bit NULL;
IF COL_LENGTH('ACE.Transactions_Keywords', 'kRequiresDetail') IS NULL
    ALTER TABLE ACE.Transactions_Keywords ADD kRequiresDetail bit NULL;
IF COL_LENGTH('ACE.PlayBooks_Library_Questions_Responses', 'pbqrKeywordsID') IS NULL
    ALTER TABLE ACE.PlayBooks_Library_Questions_Responses ADD pbqrKeywordsID nvarchar(20) NULL;
IF COL_LENGTH('ACE.Transactions_PlayBooks_Library_Questions_Responses', 'pbqrKeywordsID') IS NULL
    ALTER TABLE ACE.Transactions_PlayBooks_Library_Questions_Responses ADD pbqrKeywordsID nvarchar(20) NULL;
IF COL_LENGTH('ACE.PlayBooks_Collection_Questions_Responses', 'pbqrKeywordsID') IS NULL
    ALTER TABLE ACE.PlayBooks_Collection_Questions_Responses ADD pbqrKeywordsID nvarchar(20) NULL;
IF COL_LENGTH('ACE.Transactions_PlayBooks_Collection_Questions_Responses', 'pbqrKeywordsID') IS NULL
    ALTER TABLE ACE.Transactions_PlayBooks_Collection_Questions_Responses ADD pbqrKeywordsID nvarchar(20) NULL;
GO

---------------------------------------------------------------------------------------------- choice lists
DECLARE @SysOrg varchar(20) = ACE.GETOrganisationID('GETID', '/System'),
        @Active varchar(20) = ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active');
DECLARE @K TABLE (kFieldName varchar(200), kCategoryName varchar(50), kName varchar(50), kDescription varchar(50), kOrder int, kValue real, kRequiresDetail bit);
INSERT INTO @K VALUES
    ('Questions_Responses.pbqrResponse', 'ResponseSet_Conformity',     'Fully conforms',        'Requirement fully met',                  1, 100,  1),
    ('Questions_Responses.pbqrResponse', 'ResponseSet_Conformity',     'Partially conforms',    'Partly met - explain the gap',           2,  50,  1),
    ('Questions_Responses.pbqrResponse', 'ResponseSet_Conformity',     'Does not conform',      'Not met',                                3,   0,  0),
    ('Questions_Responses.pbqrResponse', 'ResponseSet_Implementation', 'Fully implemented',     'In place and working',                   1, 100,  1),
    ('Questions_Responses.pbqrResponse', 'ResponseSet_Implementation', 'Partially implemented', 'Partly in place - explain the gap',      2,  50,  1),
    ('Questions_Responses.pbqrResponse', 'ResponseSet_Implementation', 'Not implemented',       'Not in place',                           3,   0,  0),
    ('Questions_Responses.pbqrResponse', 'ResponseSet_Implementation', 'Not applicable',        'Not relevant - justification required',  4, NULL, 1),
    ('Groups_Members.gmRACI',            'RACI',                       'R',                     'Responsible',                            1, NULL, NULL),
    ('Groups_Members.gmRACI',            'RACI',                       'A',                     'Accountable',                            2, NULL, NULL),
    ('Groups_Members.gmRACI',            'RACI',                       'C',                     'Consulted',                              3, NULL, NULL),
    ('Groups_Members.gmRACI',            'RACI',                       'I',                     'Informed',                               4, NULL, NULL),
    ('Partner_Access.paLevel',           'PartnerAccessLevel',         'Full',                  'Acts as an Org Admin in the client',     1, NULL, NULL),
    ('Partner_Access.paLevel',           'PartnerAccessLevel',         'ReadOnly',              'Sees progress, answers and the SoA',     2, NULL, NULL),
    ('Evidence_Types.etKind',            'EvidenceKind',               'Document',              'A policy, plan or report file',          1, NULL, NULL),
    ('Evidence_Types.etKind',            'EvidenceKind',               'DataReport',            'Rows of data, e.g. a user export',       2, NULL, NULL);

INSERT INTO ACE.Keywords (OrganisationsID, StatusID, kFieldName, kCategoryName, kName, kDescription, kOrder, kSelectedValue, kRequiresDetail, Created, CreatedBy)
SELECT @SysOrg, @Active, k.kFieldName, k.kCategoryName, k.kName, k.kDescription, k.kOrder, k.kValue, k.kRequiresDetail, GETDATE(), 'System'
FROM   @K k
WHERE  NOT EXISTS (SELECT 1 FROM ACE.Keywords x WHERE x.OrganisationsID = @SysOrg AND x.kCategoryName = k.kCategoryName AND x.kName = k.kName);

-- link existing answers to their keyword (answer texts are unique across the response sets)
UPDATE r SET pbqrKeywordsID = k.KeywordsID
FROM   ACE.PlayBooks_Library_Questions_Responses r
JOIN   ACE.Keywords k ON k.OrganisationsID = @SysOrg AND k.kCategoryName LIKE 'ResponseSet[_]%' AND k.kName = r.pbqrResponse
WHERE  r.pbqrKeywordsID IS NULL;
PRINT CONCAT('Library answers linked to keywords: ', @@ROWCOUNT);

UPDATE r SET pbqrKeywordsID = k.KeywordsID
FROM   ACE.PlayBooks_Collection_Questions_Responses r
JOIN   ACE.Keywords k ON k.OrganisationsID = @SysOrg AND k.kCategoryName LIKE 'ResponseSet[_]%' AND k.kName = r.pbqrResponse
WHERE  r.pbqrKeywordsID IS NULL;
PRINT CONCAT('Collection answers linked to keywords: ', @@ROWCOUNT);

MERGE ACE.Security_Permissions AS t
USING (VALUES ('Keywords_Manage',  'LIST', 'Any',         'read a choice list'),
              ('Keywords_Manage',  '*',    'PortalAdmin', 'change choices and settings'),
              ('CodeStore_Manage', '*',    'Deny',        'deployment templates - never from the portal')) AS s (ProcName, Command, Requirement, Notes)
ON t.ProcName = s.ProcName AND t.Command = s.Command
WHEN NOT MATCHED THEN INSERT (ProcName, Command, Requirement, Notes, Modified, ModifiedBy) VALUES (s.ProcName, s.Command, s.Requirement, s.Notes, GETDATE(), 'System');
GO

---------------------------------------------------------------------------------------------- Keywords_Manage
CREATE OR ALTER PROCEDURE ACE.Keywords_Manage (
        @inCmd              varchar(20),            -- SETCHOICE | LIST
        @inCategory         varchar(50),
        @inName             varchar(50)  = null,
        @inNewName          varchar(50)  = null,    -- rename (ResponseSet_ lists only)
        @inDescription      varchar(50)  = null,
        @inOrder            int          = null,
        @inValue            real         = null,    -- score / value
        @inClearValue       bit          = 0,       -- 1 = set the value to NULL (e.g. not scored)
        @inRequiresDetail   bit          = null,
        @inBy               varchar(20)  = 'System'
)
as
--[ChangeLog
--[Version          Date        Author          Description
--[1.0              01/11/26    Rab / Claude    Initial release

set nocount on
set xact_abort on
declare @SecError varchar(400) = ACE.Session_Check('Keywords_Manage', @inCmd, null, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if ACE.Session_IsPortal() = 1 set @inBy = left(ACE.Session_UserID(), 20)

declare @SysOrg nvarchar(20) = ACE.GETOrganisationID('GETID', '/System'), @KeyID nvarchar(20), @IsAnswer bit,
        @Now datetime = getdate(), @Linked int = 0, @Added int = 0

if @inCmd not in ('SETCHOICE', 'LIST') BEGIN raiserror('Unknown command %s - use SETCHOICE or LIST.', 16, 1, @inCmd); return 1; END
set @IsAnswer = case when @inCategory like 'ResponseSet[_]%' then 1 else 0 end

if @inCmd = 'SETCHOICE' BEGIN
    if isnull(trim(@inName), '') = '' BEGIN raiserror('@inName is required.', 16, 1); return 1; END
    if @inNewName is not null and @IsAnswer = 0 BEGIN
        raiserror('Only ResponseSet_ choices can be renamed - other lists'' values are used by the system.', 16, 1); return 1;
    END
    if @inNewName is not null and exists (select 1 from ACE.Keywords where OrganisationsID = @SysOrg and kCategoryName like 'ResponseSet[_]%' and kName = trim(@inNewName)) BEGIN
        raiserror('Answer text "%s" is already used.', 16, 1, @inNewName); return 1;
    END

    select @KeyID = KeywordsID from ACE.Keywords where OrganisationsID = @SysOrg and kCategoryName = @inCategory and kName = trim(@inName)

    BEGIN TRAN
    if @KeyID is null BEGIN
        if @IsAnswer = 1 and exists (select 1 from ACE.Keywords where OrganisationsID = @SysOrg and kCategoryName like 'ResponseSet[_]%' and kName = trim(@inName)) BEGIN
            rollback; raiserror('Answer text "%s" is already used in another response set.', 16, 1, @inName); return 1;
        END
        insert into ACE.Keywords (OrganisationsID, StatusID, kFieldName, kCategoryName, kName, kDescription, kOrder, kSelectedValue, kRequiresDetail, Created, CreatedBy)
        values (@SysOrg, ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active'),
                case when @IsAnswer = 1 then 'Questions_Responses.pbqrResponse' end, @inCategory, trim(@inName), @inDescription,
                isnull(@inOrder, (select isnull(max(kOrder), 0) + 1 from ACE.Keywords where OrganisationsID = @SysOrg and kCategoryName = @inCategory)),
                case when @inClearValue = 1 then null else @inValue end, @inRequiresDetail, @Now, @inBy)
        select @KeyID = KeywordsID from ACE.Keywords where OrganisationsID = @SysOrg and kCategoryName = @inCategory and kName = trim(@inName)

        -- a new answer joins every question that uses this response set
        if @IsAnswer = 1 BEGIN
            insert into ACE.PlayBooks_Library_Questions_Responses (StatusID, PlayBooks_Library_QuestionsID, pbqrOrder, pbqrResponse, pbqrIsRequired, pbqrScore, pbqrKeywordsID, Created, CreatedBy)
            select distinct k.StatusID, r.PlayBooks_Library_QuestionsID, k.kOrder, k.kName, case when k.kRequiresDetail = 1 then 'Yes' else 'No' end, k.kSelectedValue, k.KeywordsID, @Now, @inBy
            from   ACE.PlayBooks_Library_Questions_Responses r
            join   ACE.Keywords s on s.KeywordsID = r.pbqrKeywordsID and s.kCategoryName = @inCategory
            cross join (select * from ACE.Keywords where KeywordsID = @KeyID) k
            where  not exists (select 1 from ACE.PlayBooks_Library_Questions_Responses x where x.PlayBooks_Library_QuestionsID = r.PlayBooks_Library_QuestionsID and x.pbqrKeywordsID = @KeyID)
            set @Added = @@rowcount
            insert into ACE.PlayBooks_Collection_Questions_Responses (StatusID, PlayBooks_Collection_QuestionsID, pbqrOrder, pbqrResponse, pbqrIsRequired, pbqrScore, pbqrKeywordsID, Created, CreatedBy)
            select distinct k.StatusID, r.PlayBooks_Collection_QuestionsID, k.kOrder, k.kName, case when k.kRequiresDetail = 1 then 'Yes' else 'No' end, k.kSelectedValue, k.KeywordsID, @Now, @inBy
            from   ACE.PlayBooks_Collection_Questions_Responses r
            join   ACE.Keywords s on s.KeywordsID = r.pbqrKeywordsID and s.kCategoryName = @inCategory
            cross join (select * from ACE.Keywords where KeywordsID = @KeyID) k
            where  not exists (select 1 from ACE.PlayBooks_Collection_Questions_Responses x where x.PlayBooks_Collection_QuestionsID = r.PlayBooks_Collection_QuestionsID and x.pbqrKeywordsID = @KeyID)
            set @Added += @@rowcount
        END
    END
    ELSE BEGIN
        update  ACE.Keywords
        set     kName           =   coalesce(nullif(trim(@inNewName), ''), kName),
                kDescription    =   coalesce(@inDescription, kDescription),
                kOrder          =   coalesce(@inOrder, kOrder),
                kSelectedValue  =   case when @inClearValue = 1 then null else coalesce(@inValue, kSelectedValue) end,
                kRequiresDetail =   coalesce(@inRequiresDetail, kRequiresDetail),
                Modified = @Now, ModifiedBy = @inBy
        where   KeywordsID = @KeyID
    END

    -- every linked answer follows its keyword
    if @IsAnswer = 1 BEGIN
        update  r
        set     pbqrResponse = k.kName, pbqrOrder = k.kOrder, pbqrScore = k.kSelectedValue,
                pbqrIsRequired = case when k.kRequiresDetail = 1 then 'Yes' else 'No' end, Modified = @Now, ModifiedBy = @inBy
        from    ACE.PlayBooks_Library_Questions_Responses r join ACE.Keywords k on k.KeywordsID = r.pbqrKeywordsID
        where   r.pbqrKeywordsID = @KeyID
        and     (r.pbqrResponse <> k.kName or r.pbqrOrder <> k.kOrder or isnull(r.pbqrScore, -1) <> isnull(k.kSelectedValue, -1)
                 or r.pbqrIsRequired <> case when k.kRequiresDetail = 1 then 'Yes' else 'No' end)
        set @Linked = @@rowcount
        update  r
        set     pbqrResponse = k.kName, pbqrOrder = k.kOrder, pbqrScore = k.kSelectedValue,
                pbqrIsRequired = case when k.kRequiresDetail = 1 then 'Yes' else 'No' end, Modified = @Now, ModifiedBy = @inBy
        from    ACE.PlayBooks_Collection_Questions_Responses r join ACE.Keywords k on k.KeywordsID = r.pbqrKeywordsID
        where   r.pbqrKeywordsID = @KeyID
        and     (r.pbqrResponse <> k.kName or r.pbqrOrder <> k.kOrder or isnull(r.pbqrScore, -1) <> isnull(k.kSelectedValue, -1)
                 or r.pbqrIsRequired <> case when k.kRequiresDetail = 1 then 'Yes' else 'No' end)
        set @Linked += @@rowcount
    END
    COMMIT

    select  KeywordsID, Category = kCategoryName, Value = kName, Label = kDescription, SortOrder = kOrder,
            Score = kSelectedValue, RequiresDetail = kRequiresDetail, AnswersUpdated = @Linked, AnswersAdded = @Added
    from    ACE.Keywords where KeywordsID = @KeyID
    return 0
END

-- LIST
select  KeywordsID, Category = kCategoryName, Value = kName, Label = kDescription, SortOrder = kOrder,
        Score = kSelectedValue, RequiresDetail = kRequiresDetail
from    ACE.Keywords
where   OrganisationsID = @SysOrg and kCategoryName = @inCategory
order by kOrder, kName
return 0
GO

---------------------------------------------------------------------------------------------- copy procedure v2.0 (CopyL2C keeps the answer's keyword link)
CREATE OR ALTER PROCEDURE ACE.Playbooks_Library_Catalog_Manage (
        @inCmd      varchar(20),
        @inParm1        varchar(20)   = null,   -- REFRESH: n/a | CopyL2C: Playbooks_LibraryID | CopyC2W, List*: Playbooks_CollectionID
        @inParm2        varchar(100)  = null,   -- CopyL2C: target organisation (OrganisationsID or '/Name') | CopyC2W: workbook name
        @inParm3        varchar(60)   = null,   -- CopyL2C: collection name (defaults to the library pbName)
        @inDueDate      datetime      = null,   -- CopyC2W: workbook due date
        @inSections     varchar(1000) = null,   -- CopyC2W: comma-separated section codes / names      (null = no section filter)
        @inCategories   varchar(1000) = null,   -- CopyC2W: comma-separated category names            (null = no category filter)
        @inReferences   varchar(4000) = null,   -- CopyC2W: comma-separated question references       (null = no reference filter)
        @inTitle        varchar(100)  = null,   -- CopyL2C / SETTITLE: collection title (CopyL2C default = collection name)
        @inExcludeReferences varchar(4000) = null,  -- CopyC2W: question references answered Not applicable with the reason
        @inExclusionReason   varchar(4000) = null,  -- CopyC2W: why they are left out (required with exclusions)
        @inStartDate    datetime      = null    -- CopyC2W: when the workbook starts (AssignedDate; default now)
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
--[1.8              01/11/26    Rab / Claude    Collection title (pbTitle) on CopyL2C and SETTITLE. CopyC2W: @inExcludeReferences
--[                                             with a recorded reason, @inStartDate for scheduled workbooks.
--[1.9              01/11/26    Rab / Claude    CopyC2W: excluded questions stay in the workbook, answered Not applicable
--[                                             with the exclusion reason (complete Statement of Applicability).
--[2.0              01/11/26    Rab / Claude    CopyL2C copies the answer's keyword link (pbqrKeywordsID).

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
                        Playbooks_LibraryID,                pbTitle,            Created,        CreatedBy )
        select          StatusID,       @TargetOrgID,       @CollectionName,    pbVersion,      pbDescription,
                        Playbooks_LibraryID,                coalesce(nullif(trim(@inTitle), ''), @CollectionName),
                                                                                @Now,           'System'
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
                        pbqrIsRequired, pbqrScore,      pbqrKeywordsID,     Created,        CreatedBy )
        select          r.StatusID,     m.CollectionQuestionID,             r.pbqrOrder,    r.pbqrResponse,
                        r.pbqrIsRequired, r.pbqrScore,  r.pbqrKeywordsID,   @Now,           'System'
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

---------------------------------------------------------------------------------------------------------------------- SETTITLE
if  @Cmd    =   'SETTITLE'  BEGIN  ----Collection title
    if not exists (select 1 from ACE.Playbooks_Collection where Playbooks_CollectionID = @inParm1) BEGIN
        raiserror('Collection %s not found.', 16, 1, @inParm1); return 1;
    END
    if isnull(trim(@inTitle), '') = '' BEGIN raiserror('@inTitle is required.', 16, 1); return 1; END
    update  ACE.Playbooks_Collection
    set     pbTitle = trim(@inTitle), Modified = @Now, ModifiedBy = 'System'
    where   Playbooks_CollectionID = @inParm1
    select  Playbooks_CollectionID, pbTitle, pbName, pbVersion from ACE.Playbooks_Collection where Playbooks_CollectionID = @inParm1
END ----Collection title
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

    ------------------------------------------------------------------------exclusions (applied after the filters above)
    declare @Excluded table ( Token varchar(10) primary key, Ord int )
    declare @ExcludeFilter varchar(4000)

    insert into @Excluded
    select  trim(value), min(ordinal) from string_split(@inExcludeReferences, ',', 1) where trim(value) <> '' group by trim(value)

    if exists (select 1 from @Excluded) BEGIN
        if isnull(trim(@inExclusionReason), '') = '' BEGIN
            raiserror('Give @inExclusionReason when excluding questions (it is kept with the workbook, e.g. for the Statement of Applicability).', 16, 1); return 1;
        END
        select  @Unknown = string_agg(e.Token, ', ') within group (order by e.Ord)
        from    @Excluded e where not exists (select 1 from @Q q where q.Reference = e.Token)
        if @Unknown is not null BEGIN
            raiserror('Excluded reference(s) not found in collection %s: %s.', 16, 1, @Item_CollectionID, @Unknown); return 1;
        END
        -- excluded questions stay in the workbook answered Not applicable, so they need that answer
        select  @Unknown = string_agg(e.Token, ', ') within group (order by e.Ord)
        from    @Excluded e join @Q q on q.Reference = e.Token
        where   not exists (select 1 from ACE.PlayBooks_Collection_Questions_Responses r
                            where r.PlayBooks_Collection_QuestionsID = q.QuestionID and r.pbqrResponse = 'Not applicable')
        if @Unknown is not null BEGIN
            raiserror('These cannot be excluded because they have no Not applicable answer (e.g. mandatory clauses): %s.', 16, 1, @Unknown); return 1;
        END
        select  @ExcludeFilter = string_agg(Token, ', ') within group (order by Ord) from @Excluded
    END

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
                        ExcludeFilter,      ExclusionReason,
                        Created,            CreatedBy )
        select          StatusID,           OrganisationsID,        Playbooks_LibraryID,        Playbooks_CollectionID,
                        @WorkbookName,      pbDescription,
                        coalesce(@inStartDate, @Now),           @inDueDate,             null,
                        @TotalQuestions,    0,
                        @SectionFilter,     @CategoryFilter,        @ReferenceFilter,
                        @ExcludeFilter,     case when @ExcludeFilter is not null then trim(@inExclusionReason) end,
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

        ------------------------------------------------------------------------excluded questions: Not applicable with the reason
        update  a
        set     PlayBooks_Collection_Questions_ResponsesID  =   r.PlayBooks_Collection_Questions_ResponsesID,
                ChoiceAnswer                                =   r.pbqrResponse,
                AnswerComment                               =   trim(@inExclusionReason),
                AnsweredBy                                  =   'Tailoring',
                AnsweredDate                                =   @Now
        from    ACE.Workbooks_Assignments a
        join    @Excluded e on e.Token = a.pbqQReference
        join    ACE.PlayBooks_Collection_Questions_Responses r
                on  r.PlayBooks_Collection_QuestionsID = a.PlayBooks_Collection_QuestionsID and r.pbqrResponse = 'Not applicable'
        where   a.WorkbooksID = @Item_WorkbookID

        update  ACE.Workbooks
        set     CompletedQuestions = ( select count(*) from ACE.Workbooks_Assignments
                                       where WorkbooksID = @Item_WorkbookID and PlayBooks_Collection_Questions_ResponsesID is not null )
        where   WorkbooksID = @Item_WorkbookID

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






---------------------------------------------------------------------------------------------- base views
CREATE OR ALTER VIEW ACE.Choices_View
as
select      k.KeywordsID,
            k.OrganisationsID,
            Category        =   k.kCategoryName,
            Value           =   k.kName,
            Label           =   coalesce(nullif(k.kDescription, ''), k.kName),
            SortOrder       =   k.kOrder,
            Score           =   k.kSelectedValue,
            RequiresDetail  =   k.kRequiresDetail,
            AppliesTo       =   k.kFieldName,
            Status          =   ks.kName
from        ACE.Keywords k
left join   ACE.Keywords ks on ks.KeywordsID = k.StatusID
where       k.kCategoryName like 'ResponseSet[_]%'
or          k.kCategoryName in ('RACI', 'PartnerAccessLevel', 'EvidenceKind', 'UserRole', 'OrgType', 'InclusionBasis', 'DefaultGroup', 'RecordState')
GO

CREATE OR ALTER VIEW ACE.Workbooks_Choices_View
as
select      a.OrganisationsID,
            a.WorkbooksID,
            a.Workbooks_AssignmentsID,
            Reference       =   a.pbqQReference,
            QuestionOrder   =   a.pbqQNumber,
            r.PlayBooks_Collection_Questions_ResponsesID,
            Choice          =   r.pbqrResponse,
            Label           =   coalesce(nullif(k.kDescription, ''), r.pbqrResponse),
            SortOrder       =   r.pbqrOrder,
            Score           =   r.pbqrScore,
            RequiresDetail  =   cast(case when r.pbqrIsRequired = 'Yes' then 1 else 0 end as bit),
            r.pbqrKeywordsID,
            ResponseSet     =   replace(k.kCategoryName, 'ResponseSet_', ''),
            IsCurrentAnswer =   cast(case when a.PlayBooks_Collection_Questions_ResponsesID = r.PlayBooks_Collection_Questions_ResponsesID then 1 else 0 end as bit)
from        ACE.Workbooks_Assignments                       a
join        ACE.PlayBooks_Collection_Questions_Responses    r   on  r.PlayBooks_Collection_QuestionsID = a.PlayBooks_Collection_QuestionsID
left join   ACE.Keywords                                    k   on  k.KeywordsID = r.pbqrKeywordsID
GO

CREATE OR ALTER VIEW ACE.Groups_View
as
select      g.OrganisationsID,
            Organisation        =   o.oName,
            g.GroupsID,
            GroupName           =   g.gName,
            Description         =   g.gDescription,
            Members             =   ( select count(*) from ACE.Groups_Members m where m.GroupsID = g.GroupsID ),
            Responsible         =   ( select string_agg(mv.MemberName, ', ') within group (order by mv.MemberName)
                                      from ACE.Groups_Members_View mv where mv.GroupsID = g.GroupsID and mv.RACI = 'R' ),
            Accountable         =   ( select top 1 mv.MemberName from ACE.Groups_Members_View mv where mv.GroupsID = g.GroupsID and mv.RACI = 'A' ),
            CollectionQuestions =   ( select count(*) from ACE.PlayBooks_Collection_Questions q where q.GroupsID = g.GroupsID ),
            OpenWorkbookQuestions = ( select count(*) from ACE.Workbooks_Assignments a
                                      where a.GroupsID = g.GroupsID and a.PlayBooks_Collection_Questions_ResponsesID is null ),
            Status              =   ks.kName
from        ACE.Groups          g
join        ACE.Organisations   o   on  o.OrganisationsID = g.OrganisationsID
left join   ACE.Keywords        ks  on  ks.KeywordsID = g.StatusID
GO

CREATE OR ALTER VIEW ACE.Workbooks_View
as
select      w.OrganisationsID,
            Organisation        =   o.oName,
            w.WorkbooksID,
            w.WorkBookName,
            w.PlayBooks_CollectionID,
            CollectionTitle     =   c.pbTitle,
            w.Playbooks_LibraryID,
            StartDate           =   w.AssignedDate,
            w.DueDate,
            w.CompletionDate,
            w.TotalQuestions,
            w.CompletedQuestions,
            ProgressPct         =   cast(100.0 * isnull(w.CompletedQuestions, 0) / nullif(w.TotalQuestions, 0) as decimal(5,1)),
            WorkbookState       =   case when w.CompletionDate is not null then 'Complete'
                                         when w.AssignedDate > getdate() then 'Scheduled'
                                         when w.DueDate < getdate() then 'Overdue'
                                         else 'In progress' end,
            w.SectionFilter,
            w.CategoryFilter,
            w.ReferenceFilter,
            w.ExcludeFilter,
            w.ExclusionReason
from        ACE.Workbooks               w
join        ACE.Organisations           o   on  o.OrganisationsID = w.OrganisationsID
left join   ACE.Playbooks_Collection    c   on  c.Playbooks_CollectionID = w.PlayBooks_CollectionID
GO

CREATE OR ALTER VIEW ACE.Collections_View
as
select      c.OrganisationsID,
            Organisation        =   o.oName,
            c.Playbooks_CollectionID,
            Title               =   coalesce(c.pbTitle, c.pbName),
            PlaybookName        =   c.pbName,
            Version             =   c.pbVersion,
            c.Playbooks_LibraryID,
            Description         =   c.pbDescription,
            Questions           =   ( select count(*) from ACE.PlayBooks_Collection_Questions q where q.Playbooks_CollectionID = c.Playbooks_CollectionID ),
            UnassignedQuestions =   ( select count(*) from ACE.PlayBooks_Collection_Questions q where q.Playbooks_CollectionID = c.Playbooks_CollectionID and q.GroupsID is null ),
            Workbooks           =   ( select count(*) from ACE.Workbooks w where w.PlayBooks_CollectionID = c.Playbooks_CollectionID ),
            c.Created
from        ACE.Playbooks_Collection    c
join        ACE.Organisations           o   on  o.OrganisationsID = c.OrganisationsID
GO

---------------------------------------------------------------------------------------------- portal views
CREATE OR ALTER VIEW ACE.Portal_Choices as
select * from ACE.Choices_View
where  SESSION_CONTEXT(N'ACE.OrgID') is not null
and    OrganisationsID in (ACE.GETOrganisationID('GETID', '/System'), CAST(SESSION_CONTEXT(N'ACE.OrgID') AS nvarchar(20)))
and    Category <> 'RecordState'
GO
CREATE OR ALTER VIEW ACE.Portal_Workbooks_Choices as select * from ACE.Workbooks_Choices_View where OrganisationsID = CAST(SESSION_CONTEXT(N'ACE.OrgID') AS nvarchar(20))
GO
CREATE OR ALTER VIEW ACE.Portal_Groups            as select * from ACE.Groups_View            where OrganisationsID = CAST(SESSION_CONTEXT(N'ACE.OrgID') AS nvarchar(20))
GO
CREATE OR ALTER VIEW ACE.Portal_Workbooks         as select * from ACE.Workbooks_View         where OrganisationsID = CAST(SESSION_CONTEXT(N'ACE.OrgID') AS nvarchar(20))
GO
CREATE OR ALTER VIEW ACE.Portal_Collections       as select * from ACE.Collections_View       where OrganisationsID = CAST(SESSION_CONTEXT(N'ACE.OrgID') AS nvarchar(20))
GO
CREATE OR ALTER VIEW ACE.Portal_Evidence_Types as
select EvidenceType, Name = etName, Kind = etKind, Description = etDescription, Fields = etFields, Processed = cast(case when etProcessTaskType is null then 0 else 1 end as bit)
from   ACE.Evidence_Types where Enabled = 1 and SESSION_CONTEXT(N'ACE.OrgID') is not null
GO

---------------------------------------------------------------------------------------------- security checks (copy procedure v2.0 and CodeStore_Manage)
DECLARE @Guards TABLE (ProcName sysname, Anchor nvarchar(40), Guard nvarchar(max));
INSERT INTO @Guards VALUES
('Playbooks_Library_Catalog_Manage', N'set nocount on', N'
---- security check (ACE.Security_Permissions; portal connections only)
declare @SecError varchar(400) = ACE.Session_Check(''Playbooks_Library_Catalog_Manage'', @inCmd,
        case when @inCmd = ''CopyL2C'' then ACE.Session_OrgOf(''Org'', @inParm2)
             when @inCmd in (''CopyC2W'', ''SETTITLE'', ''ListSections'', ''ListCategories'') then ACE.Session_OrgOf(''Collection'', @inParm1) end, null)
if @SecError is not null BEGIN raiserror(''%s'', 16, 1, @SecError); return 1; END
'),
('CodeStore_Manage', N'declare', N'
---- security check (ACE.Security_Permissions; portal connections only)
declare @SecError varchar(400) = ACE.Session_Check(''CodeStore_Manage'', @inCMD, null, null)
if @SecError is not null BEGIN raiserror(''%s'', 16, 1, @SecError); return 1; END
');

DECLARE @p sysname, @a nvarchar(40), @g nvarchar(max), @def nvarchar(max), @pos int, @hdr int, @done int = 0;
DECLARE gp CURSOR LOCAL FAST_FORWARD FOR SELECT ProcName, Anchor, Guard FROM @Guards;
OPEN gp; FETCH NEXT FROM gp INTO @p, @a, @g;
WHILE @@FETCH_STATUS = 0 BEGIN
    SET @def = OBJECT_DEFINITION(OBJECT_ID('ACE.' + @p));
    IF @def IS NULL RAISERROR('Procedure ACE.%s not found.', 16, 1, @p);
    IF @def NOT LIKE '%---- security check (ACE.Security_Permissions%' BEGIN
        SET @hdr = PATINDEX('%create%procedure%', @def);
        SET @pos = CHARINDEX(@a, @def, CHARINDEX('procedure', @def, @hdr));
        IF @pos = 0 RAISERROR('No "%s" in ACE.%s - cannot add the security check.', 16, 1, @a, @p);
        SET @def = STUFF(@def, @pos, 0, @g + CHAR(13) + CHAR(10));
        SET @pos = CHARINDEX('procedure', @def, @hdr);
        SET @def = LEFT(@def, @hdr - 1) + N'CREATE OR ALTER PROCEDURE' + SUBSTRING(@def, @pos + 9, LEN(@def));
        EXEC sp_executesql @def;
        SET @done += 1;
    END
    FETCH NEXT FROM gp INTO @p, @a, @g;
END
CLOSE gp; DEALLOCATE gp;
PRINT CONCAT('Security check added to ', @done, ' procedure(s).');
GO

